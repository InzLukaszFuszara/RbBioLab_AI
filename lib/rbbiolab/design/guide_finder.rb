# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require_relative "guide"
require_relative "nuclease"
require_relative "variant_overlay"
require_relative "../native"

module RbBioLab
  module Design
    # Finds guide-RNA candidates in a reference sequence.
    #
    #   finder = RbBioLab::Design::GuideFinder.new
    #   guides = finder.candidates(sequence, nuclease: :SpCas9)
    #
    # The scan runs on both strands. On the minus strand the protospacer is
    # reported with its plus-strand coordinates and its own orientation, so a
    # table of candidates sorts by position regardless of strand.
    class GuideFinder
      # :call-seq:
      #   GuideFinder.new(native: true) -> finder
      #
      # When +native+ is true the Rust PAM scanner is used if it loaded;
      # otherwise the pure-Ruby scanner runs. Both produce identical results and
      # the test suite checks them against each other.
      def initialize(native: true)
        @native = native
      end

      # True when this finder will use the native scanner.
      def native? = @native && Native.available?

      # :call-seq:
      #   candidates(sequence, nuclease: :SpCas9, strands: %i[plus minus]) -> array of Guide
      #
      # Every protospacer of +nuclease+ in +sequence+, ordered by #start then by
      # strand. Candidates whose protospacer would run off the end of the
      # sequence are not reported. Raises SequenceError when the sequence is
      # shorter than one protospacer plus its PAM.
      def candidates(sequence, nuclease: :SpCas9, strands: %i[plus minus])
        enzyme = nuclease.is_a?(Nuclease) ? nuclease : Nuclease[nuclease]
        if enzyme.rna_targeting?
          raise UnknownComponentError,
                "#{enzyme.name} targets RNA; use Design::RnaGuideFinder (v0.4)"
        end

        minimum = enzyme.spacer_length + enzyme.pam_length
        raise SequenceError, "sequence shorter than #{minimum} bases" if sequence.length < minimum

        found = []
        found.concat(scan_strand(sequence, enzyme, :plus)) if strands.include?(:plus)
        found.concat(scan_strand(sequence, enzyme, :minus)) if strands.include?(:minus)
        found.sort_by { |g| [g.start, g.strand == :plus ? 0 : 1] }
      end

      # :call-seq:
      #   apply_variants(guides, variants, chromosome: nil, sample: nil) -> array of GuideAssessment
      #
      # Overlays the patient's own variants onto the candidates. A SNP in the
      # PAM or the seed region invalidates a candidate, an indel under the site
      # invalidates it, and a PAM-distal SNP marks it as altered. Invalidated
      # candidates are returned, marked, never dropped. See VariantOverlay.
      def apply_variants(guides, variants, chromosome: nil, sample: nil)
        VariantOverlay.new(variants, chromosome: chromosome, sample: sample).apply(guides)
      end

      private

      # Scans one strand and returns its candidates with plus-strand coordinates.
      def scan_strand(sequence, enzyme, strand)
        text = strand == :plus ? sequence.to_s : sequence.reverse_complement.to_s
        pam_positions = Native.pam_scan(text, enzyme.pam, native: @native)

        pam_positions.filter_map do |pam_at|
          window = window_for(text, enzyme, pam_at)
          next if window.nil?

          build_guide(sequence, enzyme, strand, window + [text[pam_at, enzyme.pam_length]])
        end
      end

      # The protospacer that belongs to the PAM at +pam_at+, as
      # <tt>[offset, bases]</tt>, or +nil+ when it would leave the sequence.
      def window_for(text, enzyme, pam_at)
        if enzyme.pam_side == :three_prime
          spacer_at = pam_at - enzyme.spacer_length
          return nil if spacer_at.negative?
        else
          spacer_at = pam_at + enzyme.pam_length
          return nil if spacer_at + enzyme.spacer_length > text.length
        end

        bases = text[spacer_at, enzyme.spacer_length]
        return nil if bases.nil? || bases.length != enzyme.spacer_length

        [spacer_at, bases]
      end

      # Builds a Guide, translating minus-strand offsets into plus-strand
      # coordinates of the reference. +window+ is the <tt>[offset, bases,
      # pam]</tt> triple that #scan_strand found.
      def build_guide(sequence, enzyme, strand, window)
        spacer_at, spacer_text, pam_text = window
        if strand == :plus
          start = sequence.offset + spacer_at
          stop = start + enzyme.spacer_length
        else
          stop = sequence.offset + sequence.length - spacer_at
          start = stop - enzyme.spacer_length
        end

        Guide.new(spacer: Sequence.new(spacer_text, id: sequence.id, offset: start),
                  pam: pam_text, start: start, stop: stop, strand: strand,
                  nuclease: enzyme, reference_id: sequence.id)
      end
    end
  end
end
