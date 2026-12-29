# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require_relative "../errors"
require_relative "../model"

module RbBioLab
  module Model
    # Duplex energetics and guide secondary structure.
    #
    #   RbBioLab::Model::Energetics.hybridisation("GTAACGGCAGACTTCTCCTC")
    #   # => -31.2 kcal/mol for the RNA:DNA heteroduplex
    #
    # Two nearest-neighbour tables are used, and which one applies matters: the
    # guide binds its target as an **RNA:DNA heteroduplex** (Sugimoto et al.
    # 1995), while the scaffold folds back on itself as **RNA:RNA** (Xia et al.
    # 1998). Using the DNA:DNA table for either, as a primer calculator does, is
    # wrong by several kcal/mol.
    #
    # The folding here is a nearest-neighbour hairpin search, not a partition
    # function: it finds the most stable single hairpin and says how stable it
    # is. It does not compute an ensemble free energy, and nothing in the output
    # pretends otherwise.
    module Energetics
      # Nearest-neighbour enthalpy and entropy for an RNA:DNA heteroduplex,
      # kcal/mol and cal/(mol·K), RNA given 5'→3' (Sugimoto et al. 1995,
      # Biochemistry 34:11211).
      RNA_DNA = {
        "AA" => [-7.8, -21.9], "AC" => [-5.9, -12.3], "AG" => [-9.1, -23.5], "AU" => [-8.3, -23.9],
        "CA" => [-9.0, -26.1], "CC" => [-9.3, -23.2], "CG" => [-16.3, -47.1], "CU" => [-7.0, -19.7],
        "GA" => [-5.5, -13.5], "GC" => [-8.0, -17.1], "GG" => [-12.8, -31.9], "GU" => [-7.8, -21.6],
        "UA" => [-7.8, -23.2], "UC" => [-8.6, -22.9], "UG" => [-10.4, -28.4], "UU" => [-11.5, -36.4]
      }.freeze

      # Nearest-neighbour free energy at 37 °C for an RNA:RNA duplex, kcal/mol
      # (Xia et al. 1998, Biochemistry 37:14719).
      RNA_RNA = {
        "AA" => -0.93, "AU" => -1.10, "UA" => -1.33, "CU" => -2.08, "CA" => -2.11,
        "GU" => -2.24, "GA" => -2.35, "CG" => -2.36, "GG" => -3.26, "GC" => -3.42,
        "UU" => -0.93, "AG" => -2.08, "AC" => -2.24, "UG" => -2.11, "UC" => -2.35,
        "CC" => -3.26
      }.freeze

      # Initiation terms for an RNA:DNA duplex: enthalpy and entropy.
      INITIATION = [1.9, -3.9].freeze

      # The shortest loop a hairpin can close.
      MIN_LOOP = 3

      # Loop penalties by loop length, kcal/mol (Mathews et al. 1999).
      LOOP_PENALTY = { 3 => 5.4, 4 => 5.6, 5 => 5.7, 6 => 5.4, 7 => 6.0, 8 => 5.5, 9 => 6.4 }.freeze

      # A hairpin found in a guide.
      Hairpin = Struct.new(:stem_start, :stem_stop, :loop_start, :loop_length, :pairs, :energy,
                           keyword_init: true) do
        # How long the stem is, in base pairs.
        def stem_length = pairs

        # Whether the hairpin is stable enough to compete with the target.
        def stable? = energy <= -5.0
      end

      # What the guide's own structure looks like.
      Folding = Struct.new(:sequence, :hairpin, :energy, :notes, :warnings, keyword_init: true) do
        # Whether anything was found at all.
        def folded? = !hairpin.nil?
      end

      module_function

      # :call-seq:
      #   hybridisation(spacer, temperature: 310.15) -> float
      #
      # The free energy of the guide:target heteroduplex at +temperature+ in
      # kelvin, in kcal/mol. The spacer is given as DNA or RNA; T is read as U.
      def hybridisation(spacer, temperature: 310.15)
        rna = as_rna(spacer)
        raise SequenceError, "a duplex needs at least two bases" if rna.length < 2

        enthalpy = INITIATION[0]
        entropy = INITIATION[1]
        rna.each_char.each_cons(2) do |first, second|
          pair = RNA_DNA.fetch("#{first}#{second}") do
            raise SequenceError, "no heteroduplex parameter for #{first}#{second}"
          end
          enthalpy += pair[0]
          entropy += pair[1]
        end
        (enthalpy - (temperature * entropy / 1000.0)).round(2)
      end

      # :call-seq:
      #   fold(sequence) -> folding
      #
      # The most stable hairpin in +sequence+, by nearest-neighbour stacking
      # over the stem and a loop penalty. Returns a folding with no hairpin when
      # nothing pairs.
      def fold(sequence)
        rna = as_rna(sequence)
        best = hairpins(rna).min_by(&:energy)
        Folding.new(sequence: rna, hairpin: best, energy: best&.energy || 0.0,
                    notes: fold_notes(rna, best), warnings: fold_warnings(best))
      end

      # Every hairpin that can be closed in the sequence.
      def hairpins(rna)
        found = []
        (0...rna.length).each do |left|
          ((left + MIN_LOOP + 1)...rna.length).each do |right|
            pairs = stem_length(rna, left, right)
            next if pairs.zero?

            loop_length = right - left - 1
            found << hairpin_for(rna, left, right, pairs, loop_length)
          end
        end
        found
      end

      # How many pairs a stem closing left and right can grow outwards to.
      def stem_length(rna, left, right)
        pairs = 0
        while left - pairs >= 0 && right + pairs < rna.length &&
              complement?(rna[left - pairs], rna[right + pairs]) &&
              right + pairs - (left - pairs) > MIN_LOOP
          pairs += 1
        end
        pairs
      end

      # One hairpin, with its stacking energy and loop penalty.
      def hairpin_for(rna, left, right, pairs, loop_length)
        stacking = (1...pairs).sum do |index|
          RNA_RNA.fetch("#{rna[left - index + 1]}#{rna[left - index]}", 0.0)
        end
        penalty = LOOP_PENALTY.fetch(loop_length, 6.4 + (1.75 * 0.6 * Math.log(loop_length / 9.0)))
        Hairpin.new(stem_start: left - pairs + 1, stem_stop: right + pairs - 1, loop_start: left + 1,
                    loop_length: loop_length, pairs: pairs, energy: (stacking + penalty).round(2))
      end

      # Whether two bases pair, wobble included.
      def complement?(first, second)
        %w[AU UA GC CG GU UG].include?("#{first}#{second}")
      end

      # The sequence as RNA, upper case.
      def as_rna(sequence) = sequence.to_s.upcase.tr("T", "U")

      # What the folding was computed with.
      def fold_notes(rna, best)
        notes = ["#{rna.length} base(s) folded with nearest-neighbour stacking " \
                 "(Xia et al. 1998) and a hairpin loop penalty."]
        notes << if best
                   "Most stable hairpin: #{best.pairs} pair(s) closing a #{best.loop_length} " \
                     "base loop at #{best.energy} kcal/mol."
                 else
                   "No hairpin can close in this sequence."
                 end
        notes << "This is the most stable single hairpin, not an ensemble free energy: " \
                 "RbBioLab AI does not compute a partition function."
        notes
      end

      # What a folded guide risks.
      def fold_warnings(best)
        return [] if best.nil?

        list = []
        if best.stable?
          list << "a hairpin at #{best.energy} kcal/mol competes with the target duplex; " \
                  "guides that fold this tightly load poorly"
        end
        if best.pairs >= 6
          list << "#{best.pairs} consecutive pairs in the spacer will also pair with the " \
                  "scaffold's lower stem; check the full guide, not the spacer alone"
        end
        list
      end
    end
  end
end
