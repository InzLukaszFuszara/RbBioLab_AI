# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require_relative "../errors"
require_relative "../evidence"
require_relative "../product"

module RbBioLab
  module Product
    # Whether an epigenetic effect holds, which is a question of its own.
    #
    # A nuclease edit is in the sequence and stays there. An epigenetic edit is
    # a state, and a state can revert: the question "does it hold without
    # redosing" is not answered by the same evidence that answers "did it
    # work". Two things decide it, and neither is the effect size — whether the
    # cells divide, and whether the mark is one that is copied through
    # division.
    #
    # Nothing here is a permanence claim. Durability is the interval it was
    # measured over, which is the rule v2.4.0 set and this module keeps.
    module Durability
      # What has to be known before the question can be answered at all.
      QUESTIONS = {
        dividing: "Do the target cells divide? A state in a post-mitotic cell has only to " \
                  "resist reversion; in a dividing cell it has to be copied as well, and the " \
                  "two are different problems with different answers.",
        copied: "Is the mark one that is copied through division? DNA methylation has a " \
                "maintenance mechanism; most histone marks are diluted and re-established " \
                "from the sequence context, which is why they usually do not hold.",
        interval: "Over what interval was it measured? That interval is the durability claim. " \
                  "Anything beyond it is an extrapolation and is named as one.",
        population: "Was it measured per cell or as a population mean? A mean that halves is " \
                    "consistent with every cell weakening and with half the cells reverting " \
                    "entirely, and only the second is a loss of the effect.",
        redosing: "What happens on a second dose? Pre-existing immunity to the delivery and " \
                  "to the effector is the limit here, and it is measured rather than assumed."
      }.freeze

      # What this version refuses to turn the question into.
      NO_PERMANENCE =
        "Durability is the interval it was measured over. Nothing here is permanent, " \
        "irreversible or for life, and an effect that held for the length of a study held for " \
        "the length of that study."

      # Said wherever heritability comes up.
      HERITABLE_MEANS_MITOTIC =
        "Heritable here means mitotic: passed to a cell's daughters. It does not mean passed " \
        "to a person's children, and the transgenerational question is contested and outside " \
        "what this application will answer."

      module_function

      # :call-seq:
      #   Durability.assess(mark:, dividing:, interval_days: nil, per_cell: false) -> Hash
      #
      # What is known about whether this effect holds, and what is not.
      def assess(mark:, dividing:, interval_days: nil, per_cell: false)
        raise ValidationError, "say which mark the effect is" if mark.to_s.empty?

        copied = maintained?(mark)
        { mark: mark.to_s, dividing: dividing, copied: copied,
          interval_days: interval_days, per_cell: per_cell,
          answer: answer_for(copied, dividing, interval_days),
          questions: QUESTIONS,
          claims: [claim_for(mark, interval_days).to_h],
          notes: notes_for(copied, dividing, interval_days, per_cell) }
      end

      # Whether a mark has a maintenance mechanism through division.
      def maintained?(mark)
        case mark.to_s.downcase
        when /5mc|cpg|methylation|dnmt/ then true
        when /h3k9me3|h3k27me3/ then :partly
        else false
        end
      end

      # What can be said, in one phrase.
      def answer_for(copied, dividing, interval_days)
        return :not_measured if interval_days.nil?
        return :measured_over_the_interval unless dividing
        return :measured_over_the_interval if copied == true

        :measured_but_dilution_expected
      end

      # The claim, which is about the interval and nothing beyond it.
      def claim_for(mark, interval_days)
        if interval_days.nil?
          return Evidence.claim("the durability of the #{mark} effect was not measured here",
                                :measured_here, source: "no interval was given")
        end

        Evidence.claim("the #{mark} effect was measured over #{interval_days} day(s)",
                       :measured_here, source: "the user's own measurement")
      end

      # What the reader has to be told.
      def notes_for(copied, dividing, interval_days, per_cell)
        notes = [NO_PERMANENCE, HERITABLE_MEANS_MITOTIC]
        if interval_days.nil?
          notes << "No interval was given, so there is no durability claim to make. This is " \
                   "not a weak claim: it is the absence of one."
        end
        if dividing && copied != true
          notes << "The cells divide and this mark has no full maintenance mechanism, so " \
                   "dilution is expected. How fast is a measurement, not a calculation."
        end
        if dividing && copied == :partly
          notes << "H3K9me3 and H3K27me3 are partly restored after division through reader-" \
                   "writer feedback rather than copied directly, so they sit between the two " \
                   "cases and are measured rather than assumed either way."
        end
        unless per_cell
          notes << "Measured as a population mean, which cannot tell a weakening effect in " \
                   "every cell from a lost effect in some: that is the mosaic question of " \
                   "v2.9.0, and the per-cell assay answers it."
        end
        notes << "Redosing is limited by immunity to the delivery and to the effector, which " \
                 "v2.8.0 reports study by study. A durability plan that assumes a second dose " \
                 "is available has assumed the harder half."
        notes
      end

      private_class_method :maintained?, :answer_for, :claim_for, :notes_for
    end
  end
end
