# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require_relative "../errors"
require_relative "../assay"
require_relative "sanger"

module RbBioLab
  module Assay
    # TIDE: indel fractions read out of a pair of Sanger traces.
    #
    #   result = RbBioLab::Assay::Tide.decompose(control: control, sample: sample,
    #                                            cut_base: 180)
    #   result.efficiency        # fraction of the pool carrying an indel
    #   result.fractions         # indel size => fraction
    #
    # The method is Brinkman et al. 2014 (Nucleic Acids Res 42:e168): a mixed
    # trace downstream of the cut is a sum of the control trace shifted by each
    # indel size, so the fractions are the non-negative weights that best
    # explain the sample from the control.
    #
    # Two things the published method insists on, and so does this one. The
    # region **upstream** of the cut must be explained by the control alone: if
    # it is not, the traces are misaligned or the samples differ, and no
    # downstream fraction means anything. And the fit quality is reported with
    # the fractions, because a decomposition that explains a third of the signal
    # is not a measurement.
    module Tide
      # Indel sizes the decomposition considers, in bases.
      DEFAULT_RANGE = (-15..15)

      # Bases downstream of the cut used for the decomposition.
      WINDOW = 60

      # Bases upstream of the cut used to check the two traces agree.
      CONTROL_WINDOW = 40

      # Below this fit quality the result is not a measurement.
      MIN_FIT = 0.8

      # Above this upstream aberrance the traces do not match.
      MAX_UPSTREAM = 0.1

      # What the decomposition found.
      Result = Struct.new(:fractions, :fit, :upstream_aberrance, :window, :range,
                          :notes, :warnings, keyword_init: true) do
        # The fraction of the pool carrying any indel.
        def efficiency = fractions.reject { |size, _| size.zero? }.values.sum.round(4)

        # The fraction left unedited.
        def unmodified = fractions.fetch(0, 0.0).round(4)

        # The fraction whose indel shifts the reading frame.
        def frameshift = fractions.sum { |size, value| (size % 3).zero? ? 0.0 : value }.round(4)

        # The indel sizes with a fraction above +floor+, largest first.
        def ranked(floor: 0.01)
          fractions.reject { |size, value| size.zero? || value < floor }
                   .sort_by { |_, value| -value }
        end

        # Whether the fit is good enough to report as a measurement.
        def reliable? = fit >= MIN_FIT && upstream_aberrance <= MAX_UPSTREAM
      end

      module_function

      # :call-seq:
      #   decompose(control:, sample:, cut_base:, range: DEFAULT_RANGE) -> result
      #
      # Explains +sample+ as a mixture of +control+ shifted by each indel size
      # in +range+. +cut_base+ is the index, in the control's base calls, of the
      # base before the cut.
      def decompose(control:, sample:, cut_base:, range: DEFAULT_RANGE, window: WINDOW)
        sizes = range.to_a
        rows = design(control, sample, cut_base, sizes, window)
        weights = solve(rows[:design], rows[:observed], sizes.length)
        fractions = sizes.zip(normalised(weights)).to_h
        Result.new(fractions: fractions, fit: fit_of(rows[:design], rows[:observed], weights),
                   upstream_aberrance: upstream(control, sample, cut_base),
                   window: window, range: range, notes: notes_for(control, sample, cut_base, window),
                   warnings: [])
              .then { |result| result.tap { result.warnings.concat(warnings_for(result)) } }
      end

      # The design matrix and the observed signal, one row per base of the
      # window and per channel.
      def design(control, sample, cut_base, sizes, window)
        observed = []
        matrix = []
        (0...window).each do |step|
          index = cut_base + step
          break unless index < sample.base_count

          proportions = proportions_at(sample, index)
          Sanger::CHANNELS.each do |base|
            observed << proportions.fetch(base)
            matrix << sizes.map { |size| expected(control, index, size, base) }
          end
        end
        raise SequenceError, "no usable bases downstream of base #{cut_base}" if observed.empty?

        { design: matrix, observed: observed }
      end

      # What the control says this channel should read if the pool carries an
      # indel of +size+. A deletion shifts the downstream sequence earlier, so
      # the sample at a base reads what the control reads that many bases
      # later: the sign here is the indel's, negative for a deletion.
      def expected(control, index, size, base)
        shifted = index - size
        return 0.0 unless shifted.between?(0, control.base_count - 1)

        proportions_at(control, shifted).fetch(base)
      end

      # The four channel proportions at a base, from a trace or a table.
      def proportions_at(trace, index) = trace.proportions(index)

      # Non-negative least squares by coordinate descent: each weight in turn
      # takes the value that best explains what the others leave over, clamped
      # at zero, which is what keeps a fraction from going negative.
      def solve(matrix, observed, count, rounds: 200)
        weights = Array.new(count, 1.0 / count)
        rounds.times do
          count.times do |column|
            numerator = 0.0
            denominator = 0.0
            matrix.each_with_index do |row, index|
              residual = observed[index] - row.each_with_index.sum do |value, other|
                other == column ? 0.0 : value * weights[other]
              end
              numerator += row[column] * residual
              denominator += row[column]**2
            end
            weights[column] = denominator.zero? ? 0.0 : [numerator / denominator, 0.0].max
          end
        end
        weights
      end

      # Weights as fractions of the pool.
      def normalised(weights)
        total = weights.sum
        return weights.map { 0.0 } if total.zero?

        weights.map { |weight| (weight / total).round(4) }
      end

      # The fraction of the signal the fit explains, as R².
      def fit_of(matrix, observed, weights)
        mean = observed.sum / observed.length.to_f
        residual = matrix.each_with_index.sum do |row, index|
          (observed[index] - row.each_with_index.sum { |value, column| value * weights[column] })**2
        end
        total = observed.sum { |value| (value - mean)**2 }
        return 0.0 if total.zero?

        [(1.0 - (residual / total)).round(4), 0.0].max
      end

      # How much of the signal upstream of the cut the control fails to explain.
      # Upstream, the two traces are the same sequence, so this should be small.
      def upstream(control, sample, cut_base)
        start = [cut_base - CONTROL_WINDOW, 0].max
        indices = (start...cut_base).select do |index|
          index < sample.base_count && index < control.base_count
        end
        return 0.0 if indices.empty?

        differences = indices.map do |index|
          expected = proportions_at(control, index)
          seen = proportions_at(sample, index)
          Sanger::CHANNELS.sum { |base| (seen.fetch(base) - expected.fetch(base)).abs } / 2.0
        end
        (differences.sum / differences.length).round(4)
      end

      # What the decomposition was run against.
      def notes_for(control, sample, cut_base, window)
        ["Decomposed #{window} base(s) downstream of base #{cut_base + 1} (1-based).",
         "Control trace #{control.id || "unnamed"}: #{control.base_count} base call(s).",
         "Sample trace #{sample.id || "unnamed"}: #{sample.base_count} base call(s).",
         "Method: Brinkman et al. 2014, Nucleic Acids Res 42:e168."]
      end

      # What the result does not support.
      def warnings_for(result)
        list = []
        if result.upstream_aberrance > MAX_UPSTREAM
          list << "the traces disagree upstream of the cut " \
                  "(#{(result.upstream_aberrance * 100).round(1)} % aberrant signal), so they are " \
                  "misaligned or not the same amplicon; no downstream fraction here means anything"
        end
        if result.fit < MIN_FIT
          list << "the decomposition explains only #{(result.fit * 100).round(1)} % of the signal; " \
                  "report this as a failed fit, not as an editing rate"
        end
        if result.fractions.fetch(result.range.first, 0.0) > 0.02 ||
           result.fractions.fetch(result.range.last, 0.0) > 0.02
          list << "a fraction sits at the edge of the #{result.range} base range, so a larger " \
                  "indel is probably being counted at the edge; widen the range"
        end
        list
      end
    end
  end
end
