# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require_relative "../errors"
require_relative "../evidence"
require_relative "../integration"
require_relative "chain"

module RbBioLab
  module Integration
    # Durability verified by measuring in parallel rather than inferred from
    # one level.
    #
    # v2.11.0 asks whether an effect holds. This module says what it takes to
    # answer that: the same time points at three levels of the chain at once.
    # A mark that holds while the transcript recovers is a mark that has
    # stopped doing anything, and one level cannot show that.
    module Verification
      # How many levels in parallel make a durability claim worth the name.
      PARALLEL = 3

      # Said on every answer.
      ONE_LEVEL_IS_NOT_DURABILITY =
        "Durability measured at one level is durability of that level. A mark that holds while " \
        "the transcript recovers has stopped having an effect, and the mark on its own looks " \
        "like success."

      # Said on every answer.
      THE_TIME_POINTS_MUST_MATCH =
        "The levels have to be measured at the same time points, from the same cells where " \
        "possible. Three levels on three schedules are three experiments, and the comparison " \
        "between them is between schedules as much as between levels."

      module_function

      # :call-seq:
      #   Verification.plan(levels:, time_points:) -> Hash
      #
      # What the durability experiment has to be, and what it would establish.
      def plan(levels:, time_points:)
        wanted = Array(levels).map { |name| Chain[name] }
        points = Array(time_points).map { |point| Integer(point) }
        raise ValidationError, "a durability plan needs at least one time point" if points.empty?

        { levels: wanted.map(&:to_h), time_points: points.sort,
          parallel: wanted.length,
          enough: wanted.length >= PARALLEL && points.length >= 2,
          claims: [claim_for(wanted, points).to_h],
          notes: notes_for(wanted, points) }
      end

      # :call-seq:
      #   Verification.read(series) -> Hash
      #
      # What a finished series says. +series+ maps a level to its values in
      # time order, each relative to the control.
      def read(series)
        given = series.to_h { |level, values| [Chain[level].name, Array(values).map { |v| Float(v) }] }
        raise ValidationError, "a reading needs at least one level" if given.empty?

        holding = given.transform_values { |values| trend_of(values)&.then { |t| t == :held } }
        { levels: given, holding: holding,
          divergent: holding.values.uniq.length > 1,
          claims: given.map { |level, values| series_claim(level, values).to_h },
          notes: read_notes(given, holding) }
      end

      # What a series did: +:held+, +:moved+, or nil where one time point
      # cannot show a trend at all. Nil is deliberately not false — a series
      # with nothing to compare has not moved and has not held.
      def trend_of(values)
        return nil if values.length < 2

        (values.last - values.first).abs <= 0.3 ? :held : :moved
      end

      # What the plan would establish.
      def claim_for(levels, points)
        Evidence.claim("#{levels.length} level(s) measured at #{points.length} time point(s) " \
                       "up to day #{points.max}", :measured_here,
                       source: "the plan as given")
      end

      # What one level's series says.
      def series_claim(level, values)
        if values.length < 2
          return Evidence.claim("#{Chain[level].label}: one time point, so no trend",
                                :measured_here, source: "the series given")
        end

        Evidence.claim("#{Chain[level].label} #{trend_of(values)} over the series",
                       :measured_here, source: "the user's own series")
      end

      # What the planner has to be told.
      def notes_for(levels, points)
        notes = [ONE_LEVEL_IS_NOT_DURABILITY, THE_TIME_POINTS_MUST_MATCH]
        if levels.length < PARALLEL
          notes << "#{levels.length} level(s) planned. Three in parallel is what makes the " \
                   "answer a durability answer rather than one level's history."
        end
        notes << "One time point is a snapshot, not durability." if points.length < 2
        if levels.none? { |level| level.name == :phenotype }
          notes << "No phenotype level is in this plan, so it can show the molecular effect " \
                   "holding and say nothing about whether anything downstream still follows."
        end
        notes << "In dividing cells the interval has to be long enough for the cells to " \
                 "divide several times, or the plan measures the state before dilution could " \
                 "have happened."
        notes
      end

      # What the reading has to be told.
      def read_notes(_given, holding)
        notes = [ONE_LEVEL_IS_NOT_DURABILITY]
        if holding.values.uniq.length > 1
          held = holding.select { |_, value| value == true }.keys
          moved = holding.select { |_, value| value == false }.keys
          notes << "#{held.join(", ")} held while #{moved.join(", ")} moved. That is the " \
                   "disagreement durability is measured in parallel to find: the level that " \
                   "held is no longer evidence that the effect is still there."
        end
        notes << "Durability is the interval measured, which here is the span of this series " \
                 "and nothing beyond it."
        notes << "Each series is relative to its own control at each time point. A control " \
                 "measured once at the start drifts with the culture."
        notes
      end

      private_class_method :trend_of, :claim_for, :series_claim, :notes_for, :read_notes
    end
  end
end
