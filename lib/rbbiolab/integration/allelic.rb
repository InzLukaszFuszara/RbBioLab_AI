# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require_relative "../errors"
require_relative "../evidence"
require_relative "../integration"

module RbBioLab
  module Integration
    # Expression and methylation read per allele rather than per locus.
    #
    # A heterozygous edit is two experiments in one nucleus, and a locus-level
    # readout averages them. That average hides the case that matters most: an
    # edited allele silenced and the other one compensating looks, at the
    # locus, exactly like nothing having happened.
    #
    # Reading per allele needs the reads phased, which needs a variant on the
    # same molecule — the edit itself usually is one. Where nothing phases the
    # reads, this module says so instead of reporting a ratio it cannot
    # support.
    module Allelic
      # How far from even a ratio has to be before it is worth saying.
      SKEWED = 0.2

      # What a per-allele reading needs before it means anything.
      REQUIREMENTS = [
        "reads long enough to carry the edit and the measured site on one molecule, or a " \
        "variant between them that phases the shorter reads",
        "coverage counted per allele, which is half the coverage at the locus before any loss",
        "a control for mapping bias: the reference allele maps better than the other one, and " \
        "the bias looks exactly like allele-specific expression"
      ].freeze

      # Said on every answer.
      PHASING_FIRST =
        "A per-allele reading is a phasing result before it is an expression result. Without " \
        "something putting the edit and the measured site on one molecule there is no allele " \
        "to attribute anything to."

      # Said on every answer.
      MAPPING_BIAS_LOOKS_THE_SAME =
        "Reference-mapping bias produces the same pattern as allele-specific expression: the " \
        "reference allele collects more reads because it matches the reference. A result " \
        "without a bias control is a result about the aligner."

      module_function

      # :call-seq:
      #   Allelic.assess(edited:, other:, kind: :expression, phased: false) -> Hash
      #
      # The two alleles' readings, with what they do and do not establish.
      def assess(edited:, other:, kind: :expression, phased: false)
        values = [Float(edited), Float(other)]
        raise ValidationError, "an allele's reading cannot be negative" if values.any?(&:negative?)
        raise ValidationError, "both alleles read zero: there is nothing to compare" if
          values.sum.zero?

        share = values.first / values.sum
        { kind: kind.to_s.to_sym, edited: values.first, other: values.last,
          edited_share: share.round(3), skewed: (share - 0.5).abs > SKEWED,
          phased: phased, requirements: REQUIREMENTS,
          reading: reading_for(share, kind),
          claims: [claim_for(share, kind, phased).to_h],
          notes: notes_for(share, phased, kind) }
      end

      # What the ratio says, in words.
      def reading_for(share, kind)
        return "the two alleles contribute about equally to the #{kind}" if
          (share - 0.5).abs <= SKEWED
        return "the edited allele contributes less: #{(share * 100).round} % of the #{kind}" if
          share < 0.5

        "the edited allele contributes more: #{(share * 100).round} % of the #{kind}"
      end

      # What can be said, and at which level.
      def claim_for(share, kind, phased)
        unless phased
          return Evidence.claim("the per-allele #{kind} was not established, because the reads " \
                                "were not phased", :measured_here,
                                source: "no phasing was reported")
        end

        Evidence.claim("the edited allele accounts for #{(share * 100).round} % of the #{kind}",
                       :measured_here, source: "the user's own phased measurement")
      end

      # What the reader has to be told.
      def notes_for(share, phased, kind)
        notes = [PHASING_FIRST, MAPPING_BIAS_LOOKS_THE_SAME]
        unless phased
          notes << "These reads were not reported as phased, so this ratio is two numbers " \
                   "side by side rather than a per-allele result."
        end
        if (share - 0.5).abs <= SKEWED
          notes << "An even split is also what a locus-level average looks like when one " \
                   "allele is silenced and the other compensates. Only the per-allele reading " \
                   "tells those apart, which is why it was worth doing."
        end
        if kind.to_s == "methylation"
          notes << "At an imprinted locus the two alleles are meant to differ, and a skew " \
                   "there is the normal state rather than the edit's effect. Which parental " \
                   "allele carries the mark is the first thing to establish."
        end
        notes
      end

      private_class_method :reading_for, :claim_for, :notes_for
    end
  end
end
