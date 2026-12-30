# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require_relative "../errors"
require_relative "../sequence"
require_relative "../cloning"

module RbBioLab
  module Cloning
    # Primer design, with melting temperatures from the nearest-neighbour
    # model rather than a base count.
    #
    #   pair = RbBioLab::Cloning::Primer.pair(template, around: 500, purpose: :pcr)
    #   pair.forward.tm.round(1)   # => 60.4
    #   pair.product_length        # => 612
    #
    # Thermodynamics are the unified nearest-neighbour parameters of
    # SantaLucia 1998 (PNAS 95:1460), with the salt correction of SantaLucia
    # and Hicks 2004. The same model drives every purpose; what changes between
    # a PCR primer and a qPCR primer is the target temperature, the length
    # window and the product size, which are the +PURPOSES+ below.
    module Primer
      # Nearest-neighbour enthalpy in kcal/mol, 5' to 3' on the top strand.
      DELTA_H = {
        "AA" => -7.9, "TT" => -7.9, "AT" => -7.2, "TA" => -7.2,
        "CA" => -8.5, "TG" => -8.5, "GT" => -8.4, "AC" => -8.4,
        "CT" => -7.8, "AG" => -7.8, "GA" => -8.2, "TC" => -8.2,
        "CG" => -10.6, "GC" => -9.8, "GG" => -8.0, "CC" => -8.0
      }.freeze

      # Nearest-neighbour entropy in cal/(mol K), matching DELTA_H.
      DELTA_S = {
        "AA" => -22.2, "TT" => -22.2, "AT" => -20.4, "TA" => -21.3,
        "CA" => -22.7, "TG" => -22.7, "GT" => -22.4, "AC" => -22.4,
        "CT" => -21.0, "AG" => -21.0, "GA" => -22.2, "TC" => -22.2,
        "CG" => -27.2, "GC" => -24.4, "GG" => -19.9, "CC" => -19.9
      }.freeze

      # Initiation terms for a helix ending in G·C and in A·T.
      INITIATION = { gc: { h: 0.1, s: -2.8 }, at: { h: 2.3, s: 4.1 } }.freeze

      # Gas constant in cal/(mol K).
      R = 1.987

      # Default primer concentration in mol/l (250 nM), the usual PCR condition.
      DEFAULT_PRIMER = 2.5e-7

      # Default monovalent salt concentration in mol/l (50 mM).
      DEFAULT_SALT = 0.05

      # What a primer pair is for, and what that asks of it. +width+ is the
      # primer length window; +tm+ and +product+ are the other two windows.
      Purpose = Struct.new(:name, :label, :width, :tm, :product, :note, keyword_init: true)

      # The purposes RbBioLab AI designs for.
      PURPOSES = {
        pcr: Purpose.new(name: :pcr, label: "PCR", width: 18..27, tm: 58.0..64.0,
                         product: 300..1_200,
                         note: "A standard amplicon for cloning or for checking an edit."),
        qpcr: Purpose.new(name: :qpcr, label: "qPCR", width: 18..24, tm: 59.0..62.0,
                          product: 70..200,
                          note: "Short amplicons amplify efficiently; keep the two " \
                                "melting temperatures within a degree of each other."),
        sanger: Purpose.new(name: :sanger, label: "Sanger sequencing", width: 18..25,
                            tm: 55.0..62.0, product: 400..900,
                            note: "Leave at least 50 bases between the primer and the " \
                                  "edit: the first bases of a read are unusable."),
        ngs: Purpose.new(name: :ngs, label: "NGS amplicon", width: 18..25, tm: 58.0..63.0,
                         product: 200..280,
                         note: "Sized for paired 150-base reads to overlap across the " \
                               "edit; adapters are added by the second PCR.")
      }.freeze

      # One primer.
      Oligo = Struct.new(:sequence, :start, :stop, :strand, :tm, :gc_content, :tail,
                         :warnings, keyword_init: true) do
        # The primer as ordered, tail included.
        def to_s = "#{tail}#{sequence}"

        # Length of the primer as ordered.
        def length = to_s.length
      end

      # A forward and reverse primer that amplify one product.
      Pair = Struct.new(:forward, :reverse, :purpose, :product_start, :product_stop,
                        :warnings, keyword_init: true) do
        # Length of the product, tails excluded.
        def product_length = product_stop - product_start

        # Difference between the two melting temperatures.
        def tm_difference = (forward.tm - reverse.tm).abs
      end

      module_function

      # :call-seq:
      #   melting_temperature(sequence, primer: DEFAULT_PRIMER, salt: DEFAULT_SALT) -> float
      #
      # Melting temperature in degrees Celsius from the nearest-neighbour
      # model. A sequence shorter than two bases has none, and 0.0 is returned.
      def melting_temperature(sequence, primer: DEFAULT_PRIMER, salt: DEFAULT_SALT)
        text = sequence.to_s.upcase
        return 0.0 if text.length < 2

        enthalpy, entropy = thermodynamics(text)
        entropy += 0.368 * (text.length - 1) * Math.log(salt)
        ((enthalpy * 1_000) / (entropy + (R * Math.log(primer / 4)))) - 273.15
      end
      alias tm melting_temperature

      # Enthalpy and entropy of +text+, initiation included.
      def thermodynamics(text)
        enthalpy = 0.0
        entropy = 0.0
        text.each_char.each_cons(2) do |a, b|
          pair = "#{a}#{b}"
          enthalpy += DELTA_H.fetch(pair, 0.0)
          entropy += DELTA_S.fetch(pair, 0.0)
        end
        [text[0], text[-1]].each do |base|
          term = INITIATION[%w[G C].include?(base) ? :gc : :at]
          enthalpy += term[:h]
          entropy += term[:s]
        end
        [enthalpy, entropy]
      end

      # :call-seq:
      #   design(template, start:, strand:, purpose: :pcr, tail: "") -> oligo
      #
      # The primer that anneals from +start+ on +strand+, its length chosen so
      # that its melting temperature lands in the purpose's window.
      def design(template, start:, strand: :plus, purpose: :pcr, tail: "")
        spec = PURPOSES.fetch(purpose.to_s.to_sym) do
          raise UnknownComponentError,
                "unknown purpose #{purpose.inspect}; known: #{PURPOSES.keys.join(", ")}"
        end
        text = template.to_s.upcase
        best = best_length(text, start, strand, spec)
        oligo_for(text, start, strand, spec, [best, tail])
      end

      # The primer length whose melting temperature sits closest to the middle
      # of the purpose's window.
      def best_length(text, start, strand, spec)
        middle = (spec.tm.first + spec.tm.last) / 2
        spec.width.min_by do |width|
          body = body_for(text, start, strand, width)
          body.length < width ? Float::INFINITY : (melting_temperature(body) - middle).abs
        end
      end

      # The bases a primer of +width+ would anneal to, in the sense it is
      # ordered.
      def body_for(text, start, strand, width)
        return text[start, width].to_s if strand == :plus

        Sequence.new(text[[start - width + 1, 0].max..start].to_s).reverse_complement.to_s
      end

      # Builds the primer and checks it over.
      def oligo_for(text, start, strand, spec, sizing)
        width, tail = sizing
        body = body_for(text, start, strand, width)
        stop = strand == :plus ? start + body.length : start + 1
        from = strand == :plus ? start : start - body.length + 1
        sequence = Sequence.new(body)
        Oligo.new(sequence: sequence, start: from, stop: stop, strand: strand,
                  tm: melting_temperature(body), gc_content: sequence.gc_content,
                  tail: tail.to_s.upcase, warnings: oligo_warnings(sequence, spec))
      end

      # What is wrong with a primer, in the order it matters.
      def oligo_warnings(sequence, spec)
        text = sequence.to_s
        list = []
        value = melting_temperature(text)
        unless spec.tm.cover?(value)
          list << "melting temperature #{value.round(1)} °C is outside the " \
                  "#{spec.tm.first}–#{spec.tm.last} °C window for #{spec.label}"
        end
        unless (0.4..0.6).cover?(sequence.gc_content)
          list << "GC content is #{(sequence.gc_content * 100).round} %, outside 40–60 %"
        end
        list << "no G or C at the 3' end, which anchors the primer" unless %w[G C].include?(text[-1])
        list << "three or more G or C in the last five bases, which can misprime" if gc_clamp_heavy?(text)
        list << "a run of #{sequence.longest_homopolymer} identical bases" if sequence.longest_homopolymer > 4
        list << "the 3' end is self-complementary, so the primer can dimerise" if self_dimer?(text)
        list
      end

      # True when the last five bases hold three or more G or C.
      def gc_clamp_heavy?(text) = text[-5..].to_s.count("GC") >= 3

      # True when the primer's own 3' end pairs with itself over at least four
      # bases, the cheap check that catches the obvious dimers.
      def self_dimer?(text)
        tail = text[-5..].to_s
        Sequence.new(tail).reverse_complement.to_s.chars.each_cons(4).any? do |window|
          text.include?(window.join)
        end
      end

      # How far either side of the ideal start a primer may be moved to find a
      # better one.
      SEARCH_WINDOW = 40

      # :call-seq:
      #   pair(template, around:, purpose: :pcr, tails: ["", ""]) -> pair
      #
      # A primer pair that amplifies a product of the purpose's size centred on
      # +around+, a position in the template. Each primer is picked from the
      # bases within SEARCH_WINDOW of its ideal start, because moving a primer
      # a few bases is what turns a poor one into a good one.
      def pair(template, around:, purpose: :pcr, tails: ["", ""])
        spec = PURPOSES.fetch(purpose.to_s.to_sym) do
          raise UnknownComponentError,
                "unknown purpose #{purpose.inspect}; known: #{PURPOSES.keys.join(", ")}"
        end
        text = template.to_s.upcase
        half = (spec.product.first + spec.product.last) / 4
        forward = search(text, [around - half, 0].max, :plus, purpose, tails[0])
        reverse = search(text, [around + half, text.length - 1].min, :minus, purpose, tails[1])
        pair_for(forward, reverse, spec)
      end

      # The best primer whose start lies within SEARCH_WINDOW of +ideal+.
      def search(text, ideal, strand, purpose, tail)
        spec = PURPOSES.fetch(purpose)
        middle = (spec.tm.first + spec.tm.last) / 2
        starts = ((ideal - SEARCH_WINDOW)..(ideal + SEARCH_WINDOW)).select do |start|
          start >= 0 && start < text.length
        end
        candidates = starts.map do |start|
          design(text, start: start, strand: strand, purpose: purpose, tail: tail)
        end
        candidates.min_by { |oligo| [oligo.warnings.length, (oligo.tm - middle).abs] }
      end

      # Assembles a pair and checks the product.
      def pair_for(forward, reverse, spec)
        pair = Pair.new(forward: forward, reverse: reverse, purpose: spec,
                        product_start: forward.start, product_stop: reverse.stop, warnings: [])
        pair.warnings.concat(pair_warnings(pair, spec))
        pair
      end

      # What is wrong with the pair as a pair.
      def pair_warnings(pair, spec)
        list = []
        unless spec.product.cover?(pair.product_length)
          list << "the product is #{pair.product_length} bp, outside the " \
                  "#{spec.product.first}–#{spec.product.last} bp window for #{spec.label}"
        end
        if pair.tm_difference > 2.0
          list << "the two melting temperatures differ by #{pair.tm_difference.round(1)} °C; " \
                  "keep them within 2 °C"
        end
        list
      end
    end
  end
end
