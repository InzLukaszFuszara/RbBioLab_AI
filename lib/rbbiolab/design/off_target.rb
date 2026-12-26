# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require_relative "guide"
require_relative "scoring"
require_relative "../native"

module RbBioLab
  module Design
    # One candidate off-target site of a guide.
    #
    # +position+ is the 0-based plus-strand start of the protospacer in the
    # reference that was scanned.
    OffTargetHit = Struct.new(:position, :strand, :mismatches, :protospacer, :pam,
                              :score, :on_target_site, keyword_init: true) do
      # True when this hit is the guide's intended site.
      def on_target? = !!on_target_site

      # Positions, counted from the PAM-proximal end, at which the site differs
      # from the guide. The GUI highlights these in the off-target view.
      def mismatch_positions(guide)
        on = guide.spacer.to_s
        off = protospacer.to_s
        indices = (0...on.length).reject { |i| on[i] == off[i] }
        if guide.nuclease.pam_side == :three_prime
          indices.map { |i| on.length - i }
        else
          indices.map do |i|
            i + 1
          end
        end
      end

      # Hash form for reports, the CLI and the project store.
      def to_h
        {
          position: position, strand: strand, mismatches: mismatches,
          protospacer: protospacer.to_s, pam: pam, score: score&.round(6),
          on_target: on_target?
        }
      end
    end

    # Mismatch-tolerant off-target search over a reference sequence.
    #
    #   hits = RbBioLab::Design::OffTarget.scan(guide, chromosome_slice, max_mismatches: 3)
    #   hits.reject(&:on_target?).max_by(&:score)
    #
    # v0.1 scans a reference **slice** — an exon, a locus, a construct. The
    # genome-wide index and the GPU kernel arrive in v0.4; until then
    # .scan raises when handed a reference larger than MAX_REFERENCE rather than
    # running for hours, so that no caller mistakes a slice scan for a
    # genome-wide one.
    module OffTarget
      # Largest reference .scan accepts in v0.1, in bases.
      MAX_REFERENCE = 20_000_000

      module_function

      # :call-seq:
      #   OffTarget.scan(guide, reference, max_mismatches: 3, native: true) -> array of OffTargetHit
      #
      # Every site in +reference+, on both strands, whose protospacer differs
      # from the guide's by at most +max_mismatches+. Hits are scored with
      # Scoring.cfd and returned in descending score order; the guide's own site
      # is included and marked with OffTargetHit#on_target?.
      #
      # Raises Error when +reference+ is longer than MAX_REFERENCE.
      def scan(guide, reference, max_mismatches: 3, native: true)
        text = reference.respond_to?(:to_s) ? reference.to_s : reference
        if text.length > MAX_REFERENCE
          raise Error,
                "reference of #{text.length} bases exceeds the v0.1 slice limit of " \
                "#{MAX_REFERENCE}; genome-wide scanning lands in v0.4"
        end

        raw = Native.offtarget_scan(text, guide.spacer.to_s, max_mismatches, native: native)
        raw.map { |position, strand, mismatches| hit_for(guide, text, position, strand, mismatches) }
           .sort_by { |hit| [-hit.score, hit.position] }
      end

      # :call-seq:
      #   OffTarget.specificity(guide, hits) -> float
      #
      # Guide-level specificity from a scan result: the off-target scores are
      # summed and fed to Scoring.specificity. The on-target hit is excluded.
      def specificity(guide, hits)
        Scoring.specificity(guide, hits.reject(&:on_target?).map(&:score))
      end

      # Builds one OffTargetHit, reading the PAM next to the matched site.
      def hit_for(guide, text, position, strand, mismatches)
        enzyme = guide.nuclease
        protospacer = text[position, guide.length].to_s
        protospacer = Native.ruby_revcomp(protospacer) if strand == :minus
        pam = pam_at(text, position, guide.length, enzyme, strand)

        OffTargetHit.new(
          position: position, strand: strand, mismatches: mismatches,
          protospacer: protospacer, pam: pam,
          score: Scoring.cfd(guide, protospacer, offtarget_pam: pam),
          on_target_site: position == guide.start && strand == guide.strand
        )
      end

      # The PAM bases that belong to a site, in the site's own orientation, or
      # an empty string when the PAM would fall outside the reference.
      def pam_at(text, position, spacer_length, enzyme, strand)
        width = enzyme.pam_length
        three_prime = enzyme.pam_side == :three_prime
        at = if (three_prime && strand == :plus) || (!three_prime && strand == :minus)
               position + spacer_length
             else
               position - width
             end
        return "" if at.negative? || at + width > text.length

        bases = text[at, width]
        strand == :minus ? Native.ruby_revcomp(bases) : bases
      end

      private_class_method :hit_for, :pam_at
    end
  end
end
