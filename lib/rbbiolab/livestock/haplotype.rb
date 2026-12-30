# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require_relative "../errors"
require_relative "../sequence"
require_relative "../design/nuclease"

module RbBioLab
  module Livestock
    # One guide against the variants that segregate in the breed around it.
    #
    # A guide designed on a reference assembly is a guide designed on one
    # animal. In a farm population the neighbouring bases are often segregating
    # too, and where a variant falls decides what happens:
    #
    # * **In the PAM** the guide does not cut that haplotype at all. The
    #   nuclease has nowhere to bind, and the animal looks like a failed
    #   injection rather than a mismatched design.
    # * **In the PAM-proximal seed** it usually does not cut, which in a
    #   population means the design works in some animals and not others.
    # * **In the PAM-distal tail** the cut is generally unaffected, but the
    #   amino acid may not be: a variant is a variant whether or not it is in
    #   reach of the nuclease.
    # * **Outside the protospacer** nothing changes for the cut.
    #
    #   report = RbBioLab::Livestock::Haplotype.compare(
    #     "CGTTATCCTACTATGAGAAA", sequence: prnp, variants: { "codon 136 A>V" => 404 }
    #   )
    #   report.worst   # => :in_tail
    #
    # The positions are positions in the sequence the user handed in, 0-based,
    # because that is the only coordinate the window and the user share.
    class Haplotype
      # Where one variant falls relative to the guide.
      class Overlap
        # [String] the variant's label, as the user named it.
        attr_reader :label
        # [Integer] the variant's position in the sequence, 0-based.
        attr_reader :position
        # [Symbol] +:breaks_pam+, +:in_seed+, +:in_tail+ or +:outside+.
        attr_reader :verdict
        # [Integer, nil] the position inside the protospacer, 1 at the
        # PAM-distal end, nil when the variant is outside it.
        attr_reader :offset
        # [String, nil] the base the handed-in sequence carries there.
        attr_reader :base

        # :call-seq:
        #   Overlap.new(label:, position:, verdict:, offset: nil, base: nil) -> overlap
        #
        # Builds one variant's answer. Haplotype.compare makes these.
        def initialize(label:, position:, verdict:, offset: nil, base: nil)
          @label = label.freeze
          @position = position
          @verdict = verdict
          @offset = offset
          @base = base&.freeze
          freeze
        end

        # True when this variant stops the guide cutting that haplotype.
        def blocking? = @verdict == :breaks_pam

        # The sentence this variant contributes.
        def sentence
          case @verdict
          when :breaks_pam
            "#{@label} at #{@position} falls in the PAM: on that haplotype this guide does " \
            "not cut at all"
          when :in_seed
            "#{@label} at #{@position} falls in the seed, #{@offset} of 20 from the PAM-distal " \
            "end: expect no cut on that haplotype"
          when :in_tail
            "#{@label} at #{@position} falls in the PAM-distal tail, position #{@offset} of 20: " \
            "the cut is usually unaffected, the codon is not"
          else
            "#{@label} at #{@position} is outside the protospacer and its PAM"
          end
        end

        # The entry as a Hash.
        def to_h
          { label: @label, position: @position, verdict: @verdict, offset: @offset, base: @base }
        end
      end

      # What one guide meets in this breed.
      class Report
        # [String] the spacer examined.
        attr_reader :spacer
        # [Design::Nuclease] the nuclease whose PAM was required.
        attr_reader :nuclease
        # [Integer, nil] where the protospacer starts, 0-based, nil when absent.
        attr_reader :position
        # [Symbol, nil] +:plus+ or +:minus+, nil when absent.
        attr_reader :strand
        # [String, nil] the PAM found beside it.
        attr_reader :pam
        # [Array<Overlap>] one entry per variant, as they were given.
        attr_reader :overlaps
        # [Array<String>] what this answer does not settle.
        attr_reader :notes

        # :call-seq:
        #   Report.new(spacer:, nuclease:, overlaps:, position: nil, strand: nil,
        #              pam: nil, notes: []) -> report
        #
        # Builds the answer for one guide against the variants around it.
        def initialize(spacer:, nuclease:, overlaps:, position: nil, strand: nil, pam: nil,
                       notes: [])
          @spacer = spacer.freeze
          @nuclease = nuclease
          @overlaps = overlaps.freeze
          @position = position
          @strand = strand
          @pam = pam&.freeze
          @notes = notes.map(&:freeze).freeze
          freeze
        end

        # True when the guide was found in the sequence at all.
        def found? = !@position.nil?

        # The variants that fall in the protospacer or its PAM.
        def hits = @overlaps.reject { |overlap| overlap.verdict == :outside }

        # The most serious verdict found, or +:none+.
        def worst
          %i[breaks_pam in_seed in_tail].find { |kind| @overlaps.any? { |o| o.verdict == kind } } ||
            :none
        end

        # The headline a window prints.
        def summary
          return "#{@spacer}: not found in the sequence given" unless found?

          "#{@spacer}: #{@position} on the #{@strand} strand, PAM #{@pam}; " \
            "#{hits.length} of #{@overlaps.length} variants in reach"
        end

        # The report as a Hash.
        def to_h
          { spacer: @spacer, nuclease: @nuclease.name, found: found?, position: @position,
            strand: @strand, pam: @pam, worst: worst, overlaps: @overlaps.map(&:to_h),
            notes: @notes }
        end
      end

      # How many PAM-proximal bases are treated as the seed. Published
      # mismatch-tolerance work puts the sensitive region in roughly the
      # PAM-proximal half of the protospacer; the boundary is a convention and
      # the report says so.
      SEED_LENGTH = 12

      # The sentences every report carries, whatever it found.
      STANDING_NOTES = [
        "The variants examined are the ones handed in. A variant nobody genotyped is not a " \
        "variant that is not there.",
        "The seed boundary is a convention, not a threshold: a seed mismatch sometimes cuts " \
        "and a tail mismatch sometimes does not.",
        "This says what a haplotype does to the guide, never what the edit does to the animal.",
        "The reference assembly is one animal: whether the animal you are editing carries " \
        "these variants is a genotyping result, not a lookup."
      ].freeze

      class << self
        # :call-seq:
        #   Haplotype.compare(spacer, sequence:, variants:, nuclease: :SpCas9) -> Report
        #
        # Finds +spacer+ in +sequence+ and places each variant relative to it.
        # +variants+ maps a label to a 0-based position in that sequence.
        # Raises ArgumentError when the spacer is empty.
        def compare(spacer, sequence:, variants:, nuclease: :SpCas9)
          text = spacer.to_s.upcase
          raise ArgumentError, "the spacer is empty" if text.empty?

          enzyme = Design::Nuclease[nuclease]
          bases = sequence.to_s.upcase
          site = locate(text, bases, enzyme)
          overlaps = (variants || {}).map do |label, position|
            place(label.to_s, Integer(position), site, text.length, bases)
          end
          Report.new(spacer: text, nuclease: enzyme, overlaps: overlaps, position: site&.fetch(:position),
                     strand: site&.fetch(:strand), pam: site&.fetch(:pam), notes: STANDING_NOTES)
        end

        private

        # The first exact site of the spacer with a PAM this nuclease reads,
        # searched on both strands, reported on the forward strand.
        def locate(spacer, bases, enzyme)
          forward = exact(spacer, bases, enzyme)
          if forward
            return { position: forward[:index], strand: :plus, pam: forward[:pam],
                     pam_side: :right }
          end

          reverse = exact(spacer, Sequence.new(bases).reverse_complement.to_s, enzyme)
          return nil unless reverse

          position = bases.length - reverse[:index] - spacer.length
          { position: position, strand: :minus, pam: reverse[:pam], pam_side: :left }
        end

        # One exact hit of the spacer followed by a PAM, or nil.
        def exact(spacer, bases, enzyme)
          index = -1
          while (index = bases.index(spacer, index + 1))
            pam = bases[index + spacer.length, enzyme.pam_length].to_s
            return { index: index, pam: pam } if enzyme.pam_matches?(pam)
          end
          nil
        end

        # Where one variant falls relative to the site that was found.
        def place(label, position, site, length, bases)
          base = bases[position]
          return Overlap.new(label: label, position: position, verdict: :outside, base: base) if site.nil?

          start = site[:position]
          pam_range = pam_positions(site, start, length)
          if pam_range.include?(position)
            Overlap.new(label: label, position: position, verdict: :breaks_pam, base: base)
          elsif (start...(start + length)).cover?(position)
            offset = site[:strand] == :plus ? position - start + 1 : start + length - position
            verdict = offset > length - SEED_LENGTH ? :in_seed : :in_tail
            Overlap.new(label: label, position: position, verdict: verdict, offset: offset,
                        base: base)
          else
            Overlap.new(label: label, position: position, verdict: :outside, base: base)
          end
        end

        # The forward-strand positions the PAM occupies.
        def pam_positions(site, start, length)
          pam_length = site[:pam].to_s.length
          if site[:pam_side] == :right
            ((start + length)...(start + length + pam_length))
          else
            ((start - pam_length)...start)
          end
        end
      end
    end
  end
end
