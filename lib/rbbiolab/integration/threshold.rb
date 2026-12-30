# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require_relative "../errors"
require_relative "../evidence"
require_relative "../integration"

module RbBioLab
  module Integration
    # How much protein a phenotype needs, fitted from the user's own
    # dose-response in their own system.
    #
    # The refusal that shapes this module: **a model of human patients is not
    # built here.** A quantitative systems pharmacology model fed by protein
    # data is useful for an animal or an in-vitro system and is exactly the
    # no-human-dose refusal under another name once its subject is a person.
    # v0.8 left the population model out for that reason, and it stays out.
    # +fit+ refuses a human species by name.
    module Threshold
      # The systems a threshold may be fitted for.
      SYSTEMS = %w[cell_line primary_cells organoid mouse rat macaque pig].freeze

      # The ways a person can be named, refused by all of them.
      HUMAN = /\A(human|homo[\s_]?sapiens|patient|person|man|woman|child|donor)\z/i

      # Said on every fit.
      NOT_A_HUMAN_MODEL =
        "This is a threshold in the system it was measured in. It is not a model of a patient, " \
        "and no human threshold, dose or exposure is calculated here or anywhere in this " \
        "application."

      # Said on every fit.
      A_THRESHOLD_IS_NOT_A_MECHANISM =
        "A threshold is where this assay's output changed in this system. It is not a statement " \
        "about how much protein the cell needs for anything else, and it does not transfer to " \
        "another readout."

      module_function

      # :call-seq:
      #   Threshold.fit(points, system:, readout:) -> Hash
      #
      # The protein level at which the readout changed. +points+ maps a protein
      # level, relative to the control, to the readout at that level.
      def fit(points, system:, readout:)
        refuse_a_person(system)
        unless SYSTEMS.include?(system.to_s)
          raise UnknownComponentError,
                "unknown system #{system.inspect}; known: #{SYSTEMS.join(", ")}"
        end

        series = normalise(points)
        if series.length < 3
          raise ValidationError, "a threshold needs at least three points to be more than a line " \
                                 "between two"
        end

        crossing = crossing_of(series)
        { system: system.to_s, readout: readout.to_s, points: series,
          threshold: crossing, bracketed_by: bracket_of(series, crossing),
          claims: [claim_for(crossing, system, readout).to_h],
          notes: notes_for(series, crossing) }
      end

      # The refusal, raised by name.
      def refuse_a_person(system)
        return unless system.to_s.match?(HUMAN)

        raise SafetyRefusal,
              ["RbBioLab AI does not model human patients. A threshold fitted for a person is a " \
               "human exposure-response model, which is the no-human-dose refusal under another " \
               "name.",
               "Fit it in the system you measured: #{SYSTEMS.join(", ")}.",
               "What an animal model does and does not answer is in the translational module, " \
               "which says in each case what cannot be carried across to a person."]
      end

      # The points, as protein level to readout.
      def normalise(points)
        points.to_h { |level, value| [Float(level), Float(value)] }
              .sort.to_h
      rescue ArgumentError, TypeError
        raise ValidationError, "each point is a protein level and the readout at that level, " \
                               "both as numbers relative to the control"
      end

      # The protein level at which the readout crossed half of its own range.
      def crossing_of(series)
        values = series.values
        midpoint = (values.min + values.max) / 2.0
        pairs = series.to_a
        pairs.each_cons(2) do |(level_a, value_a), (level_b, value_b)|
          next unless (value_a - midpoint) * (value_b - midpoint) <= 0
          next if value_a == value_b

          span = (midpoint - value_a) / (value_b - value_a)
          return (level_a + (span * (level_b - level_a))).round(3)
        end
        nil
      end

      # The two measured points the crossing sits between.
      def bracket_of(series, crossing)
        return nil if crossing.nil?

        below = series.keys.select { |level| level <= crossing }.max
        above = series.keys.select { |level| level >= crossing }.min
        [below, above]
      end

      # What can be said about the fit.
      def claim_for(crossing, system, readout)
        if crossing.nil?
          return Evidence.claim("the #{readout} did not cross its own midpoint across these " \
                                "points, so no threshold was found", :measured_here,
                                source: "the series given")
        end

        Evidence.claim("in #{system}, the #{readout} changed around a protein level of " \
                       "#{crossing} relative to the control", :measured_here,
                       source: "the user's own dose-response")
      end

      # What the reader has to be told.
      def notes_for(series, crossing)
        notes = [NOT_A_HUMAN_MODEL, A_THRESHOLD_IS_NOT_A_MECHANISM]
        notes << if crossing.nil?
                   "No crossing was found. Either the readout did not respond across the range " \
                     "measured, or the range did not reach the threshold: those two look alike " \
                     "here and a wider range separates them."
                 else
                   "The threshold is interpolated between two measured points and is no more " \
                     "precise than the gap between them. It is read as 'between these two " \
                     "levels', not as the number itself."
                 end
        if series.length < 5
          notes << "#{series.length} points. A curve fitted to few points is a line through " \
                   "them, and the shape near the threshold is what a dose-response is for."
        end
        notes << "Every level here is protein relative to this experiment's control, which is " \
                 "the level v2.9.0's peptide check has to have covered: a threshold fitted on " \
                 "a protein measurement that could not see the edit is a threshold about " \
                 "nothing."
        notes
      end

      private_class_method :refuse_a_person, :normalise, :crossing_of, :bracket_of, :claim_for,
                           :notes_for
    end
  end
end
