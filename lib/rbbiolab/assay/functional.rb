# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require_relative "../errors"
require_relative "../assay"

module RbBioLab
  module Assay
    # Functional readouts: did the edit do what it was for?
    #
    #   summary = RbBioLab::Assay::Functional.summarise(
    #     edited: [1.9, 2.1, 2.0], control: [1.0, 1.1, 0.9], readout: :expression
    #   )
    #   summary.fold_change   # => 2.0
    #
    # Editing efficiency is not a result. A pool can be 90 % edited and change
    # nothing, so this is where the project records what the edit did to the
    # message, the protein or the phenotype.
    #
    # The statistics are deliberately plain: group means, spread, fold change,
    # Welch's t and Hedges' g. Welch's t is used rather than Student's because
    # an edited group and a control rarely have the same variance. With three
    # replicates a p-value is a weak thing, and the summary says so instead of
    # printing it as though it settled the question.
    module Functional
      # The readouts RbBioLab AI summarises, and how each behaves.
      READOUTS = {
        expression: { label: "Transcript level", scale: :ratio,
                      note: "Normalise to a reference gene before this, not after." },
        protein: { label: "Protein level", scale: :ratio,
                   note: "A transcript change need not reach the protein, and a frameshift " \
                         "allele can still be translated from a downstream start codon." },
        phenotype: { label: "Phenotype", scale: :ratio,
                     note: "Attributable to the edit only in a clonal line; in a pool it " \
                           "belongs to the mixture." },
        single_cell: { label: "Single-cell summary", scale: :fraction,
                       note: "A fraction of cells, so the unit is cells and not signal; " \
                             "replicates are animals or wells, never cells." }
      }.freeze

      # Below this many replicates per group, no p-value is reported.
      MIN_REPLICATES = 3

      # What the readout showed.
      Summary = Struct.new(:readout, :edited_mean, :control_mean, :edited_sd, :control_sd,
                           :replicates, :fold_change, :difference, :t_statistic, :effect_size,
                           :notes, :warnings, keyword_init: true) do
        # Whether the two groups differ by more than their spread.
        def separated? = !t_statistic.nil? && t_statistic.abs >= 2.0

        # The direction of the change.
        def direction
          return :none if difference.zero?

          difference.positive? ? :up : :down
        end

        # How the result reads in a figure legend.
        def label
          return "#{READOUTS.fetch(readout)[:label]}: no change" if direction == :none

          format("%s: %.2f-fold %s", READOUTS.fetch(readout)[:label], fold_change, direction)
        end
      end

      module_function

      # :call-seq:
      #   summarise(edited:, control:, readout: :expression) -> summary
      #
      # Compares an edited group against a control. Both need at least two
      # values; a group of one is a measurement, not a replicate, and is
      # refused by name.
      def summarise(edited:, control:, readout: :expression)
        entry = READOUTS.fetch(readout.to_sym) do
          raise UnknownComponentError, "unknown readout #{readout.inspect}; " \
                                       "known: #{READOUTS.keys.join(", ")}"
        end
        values = [Array(edited).map(&:to_f), Array(control).map(&:to_f)]
        values.each do |group|
          if group.length < 2
            raise SequenceError, "a group of #{group.length} is not replicated; " \
                                 "two or more values are needed"
          end
        end
        build(readout.to_sym, entry, values)
      end

      # The summary itself, once the groups are known to be usable.
      def build(readout, entry, values)
        edited, control = values
        replicates = [edited.length, control.length].min
        Summary.new(readout: readout, replicates: replicates,
                    edited_mean: mean(edited).round(4), control_mean: mean(control).round(4),
                    edited_sd: deviation(edited).round(4), control_sd: deviation(control).round(4),
                    fold_change: fold(edited, control), difference: (mean(edited) - mean(control)).round(4),
                    t_statistic: welch(edited, control), effect_size: hedges(edited, control),
                    notes: notes_for(entry, replicates),
                    warnings: warnings_for(entry, [edited, control], replicates))
      end

      # The mean of a group.
      def mean(values) = values.sum / values.length.to_f

      # The sample standard deviation of a group.
      def deviation(values)
        return 0.0 if values.length < 2

        average = mean(values)
        Math.sqrt(values.sum { |value| (value - average)**2 } / (values.length - 1))
      end

      # The fold change, or +nil+ when the control is zero and there is none.
      def fold(edited, control)
        base = mean(control)
        return nil if base.zero?

        (mean(edited) / base).round(4)
      end

      # Welch's t: the difference in means over the pooled standard error,
      # without assuming the two groups share a variance.
      def welch(edited, control)
        error = Math.sqrt(((deviation(edited)**2) / edited.length) +
                          ((deviation(control)**2) / control.length))
        return nil if error.zero?

        ((mean(edited) - mean(control)) / error).round(3)
      end

      # Hedges' g: the difference in means in units of the pooled spread, with
      # the small-sample correction that matters at three replicates.
      def hedges(edited, control)
        total = edited.length + control.length
        pooled = Math.sqrt((((edited.length - 1) * (deviation(edited)**2)) +
                            ((control.length - 1) * (deviation(control)**2))) / (total - 2).to_f)
        return nil if pooled.zero?

        correction = 1.0 - (3.0 / ((4.0 * total) - 9.0))
        (((mean(edited) - mean(control)) / pooled) * correction).round(3)
      end

      # What the readout is and how it behaves.
      def notes_for(entry, replicates)
        ["#{entry[:label]}: #{entry[:note]}",
         "#{replicates} replicate(s) per group.",
         "Welch's t is used, because an edited group and its control rarely share a variance."]
      end

      # What the summary does not support.
      def warnings_for(entry, groups, replicates)
        edited, control = groups
        list = []
        if replicates < MIN_REPLICATES
          list << "#{replicates} replicate(s) per group is below #{MIN_REPLICATES}; no p-value " \
                  "is reported, and the effect size is the thing to read"
        end
        spread = [deviation(edited), deviation(control)].max
        if spread >= (mean(edited) - mean(control)).abs
          list << "the spread within a group is as large as the difference between the groups, " \
                  "so this is not a separation"
        end
        if entry[:scale] == :fraction
          list << "the unit here is cells; replicates must be wells or animals, because cells " \
                  "from one well are not independent"
        end
        list
      end
    end
  end
end
