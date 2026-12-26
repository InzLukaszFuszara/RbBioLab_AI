# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require_relative "../errors"
require_relative "../safety/gate"
require_relative "../model"
require_relative "../delivery/animal"

module RbBioLab
  module Model
    # How a vector and its product rise and fall over time, in an animal study.
    #
    #   run = RbBioLab::Model::Kinetics.simulate(:macaque, vector: :AAV8,
    #                                            dose_vg_per_kg: 2.0e12)
    #   run.peak_expression   # when expression plateaus, and at what level
    #
    # This is a one-compartment model of the vector in blood plus a first-order
    # rise of the product it makes: the shape published animal studies show, with
    # the half-lives they measured. It is a planning sketch for a protocol — when
    # to bleed the animal, when to expect a plateau — and not a
    # pharmacokinetic model of anything else.
    #
    # Nothing here applies to a person. #simulate refuses a human species, as
    # Delivery::Animal and Delivery::Dose do, and for the same reason: an animal
    # curve does not convert into a human one, and that conversion is what a
    # toxicology package, a regulatory file and a physician are for.
    module Kinetics
      # Vector behaviour measured in animals: how fast the vector clears from
      # blood, how fast its product rises, and how long the product lasts.
      PROFILES = {
        AAV8: { clearance_h: 6.0, onset_days: 7.0, plateau_days: 28.0, duration_months: 24,
                reference: "Nakai et al. 2005, J Virol 79:214",
                note: "Episomal, so expression outlasts the vector by months in a " \
                      "tissue that does not divide, and is diluted out in one that does." },
        AAV9: { clearance_h: 8.0, onset_days: 10.0, plateau_days: 28.0, duration_months: 18,
                reference: "Zincarelli et al. 2008, Mol Ther 16:1073",
                note: "Slower blood clearance than AAV8 and a wider tissue range." },
        lnp_mrna: { clearance_h: 2.0, onset_days: 0.25, plateau_days: 1.0, duration_months: 0,
                    reference: "Akinc et al. 2010, Mol Ther 18:1357",
                    note: "The message is translated within hours and gone within days; " \
                          "the edit it makes is what remains." },
        lentivirus: { clearance_h: 4.0, onset_days: 3.0, plateau_days: 14.0, duration_months: 240,
                      reference: "Naldini et al. 1996, Science 272:263",
                      note: "Integrated, so expression lasts the life of the cell and its " \
                            "daughters." }
      }.freeze

      # Timepoints a protocol samples at, in days.
      DEFAULT_TIMEPOINTS = [0.04, 0.25, 1, 3, 7, 14, 28, 56, 90].freeze

      # One sampled timepoint.
      Point = Struct.new(:day, :vector_fraction, :expression_fraction, keyword_init: true) do
        # The timepoint as a bench instruction.
        def label
          return format("%.0f h", day * 24) if day < 1

          format("day %d", day)
        end
      end

      # The whole curve.
      Run = Struct.new(:species, :vector, :dose_vg_per_kg, :total_vg, :points, :profile,
                       :notes, :warnings, keyword_init: true) do
        # The day expression reaches its plateau.
        def plateau_day = profile[:plateau_days]

        # The vector's half-life in blood, in hours.
        def half_life_h = profile[:clearance_h]

        # When to take the first sample: before the vector has cleared.
        def first_sample = points.first

        # The timepoints where expression is above a tenth of its plateau.
        def informative = points.select { |point| point.expression_fraction >= 0.1 }
      end

      module_function

      # :call-seq:
      #   simulate(species, vector:, dose_vg_per_kg: nil, weight_kg: nil,
      #            timepoints: DEFAULT_TIMEPOINTS) -> run
      #
      # The vector and expression curves for one animal. The dose defaults to
      # the middle of the published range for that species. Refuses a human
      # species outright.
      def simulate(species, vector:, dose_vg_per_kg: nil, weight_kg: nil,
                   timepoints: DEFAULT_TIMEPOINTS, intent: nil)
        Safety::Gate.enforce!(intent: intent, cell_type: :somatic) if intent
        Delivery::Animal.refuse_person!(species)
        entry = self[vector]
        study = Delivery::Animal.vector_dose(species, vector: vector, weight_kg: weight_kg)
        dose = dose_vg_per_kg || study.vg_per_kg
        Run.new(species: study.species, vector: vector.to_sym, dose_vg_per_kg: dose,
                total_vg: (dose * study.weight_kg).round, profile: entry,
                points: timepoints.map { |day| point_for(day, entry) },
                notes: notes_for(entry, study, vector), warnings: warnings_for(entry, dose, study))
      end

      # A vector profile by name.
      def [](name)
        PROFILES.fetch(name.to_sym) do
          raise UnknownComponentError,
                "no kinetic profile for #{name.inspect}; known: #{PROFILES.keys.join(", ")}"
        end
      end

      # The two curves at one timepoint: the vector decaying, the product rising.
      def point_for(day, entry)
        hours = day * 24.0
        vector = Math.exp(-Math.log(2) * hours / entry[:clearance_h])
        rise = 1.0 - Math.exp(-Math.log(2) * day / entry[:onset_days])
        decay = expression_decay(day, entry)
        Point.new(day: day, vector_fraction: vector.round(4),
                  expression_fraction: (rise * decay).round(4))
      end

      # How much of the plateau is left at this day, once the product starts to
      # fade. A duration of zero means the product is transient.
      def expression_decay(day, entry)
        months = entry[:duration_months]
        return Math.exp(-Math.log(2) * day / [entry[:plateau_days], 0.5].max) if months.zero?
        return 1.0 if day <= entry[:plateau_days]

        Math.exp(-Math.log(2) * (day - entry[:plateau_days]) / (months * 30.0))
      end

      # What the curve was built from.
      def notes_for(entry, study, vector)
        ["#{vector}: #{entry[:note]}",
         "Vector half-life in blood #{entry[:clearance_h]} h; expression rises with a " \
         "#{entry[:onset_days]} day half-time and plateaus around day #{entry[:plateau_days]}.",
         "Dose taken from the published range for #{study.species}.",
         "Reference: #{entry[:reference]}."]
      end

      # What the curve does not say.
      def warnings_for(entry, dose, study)
        list = ["this is a one-compartment sketch fitted to published animal data, not a " \
                "pharmacokinetic model; it says when to sample, not what will happen"]
        range = Delivery::Animal::SPECIES.fetch(study.species).vg_per_kg
        unless dose.between?(range.first, range.last)
          list << "#{format("%.1e", dose)} vg/kg is outside the published range for " \
                  "#{study.species} (#{format("%.1e", range.first)} to " \
                  "#{format("%.1e", range.last)}); the curve's shape was measured inside it"
        end
        if entry[:duration_months].zero?
          list << "the product is transient: sampling after a few days measures the edit it " \
                  "left behind, not the product"
        end
        list
      end
    end
  end
end
