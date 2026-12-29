# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require_relative "../errors"
require_relative "../safety/gate"
require_relative "../delivery"

module RbBioLab
  module Delivery
    # Vector doses for an animal study, in vector genomes per kilogram.
    #
    #   study = RbBioLab::Delivery::Animal.vector_dose(:macaque, vector: :AAV8,
    #                                                  weight_kg: 4.0)
    #   study.total_vg      # how much virus the animal gets
    #
    # The figures are the doses published studies gave to that species by that
    # route, as a range, not a dose derived for anything else. A species is a
    # row in the table or it is refused: scaling between species is the part of
    # a programme that a toxicology package exists to answer, and a converted
    # number here would look like an answer to it.
    #
    # Nothing in this module applies to a person. Dose#systemic refuses that
    # outright, and so does #vector_dose when the species is human.
    module Animal
      # A species and how a published study dosed it.
      Species = Struct.new(:name, :label, :typical_weight_kg, :vg_per_kg, :route, :reference,
                           :note, keyword_init: true) do
        # The middle of the published range.
        def midpoint = ((vg_per_kg.first + vg_per_kg.last) / 2.0)
      end

      # A dose worked out for one animal.
      Study = Struct.new(:species, :vector, :weight_kg, :vg_per_kg, :total_vg, :route,
                         :notes, :warnings, keyword_init: true) do
        # The dose written the way a paper writes it, e.g. "2.0e+13 vg/kg".
        def label = format("%.1e vg/kg", vg_per_kg)
      end

      # The species RbBioLab AI has published systemic AAV doses for. Each
      # +vg_per_kg+ is the range those studies used, low to high.
      SPECIES = {
        mouse: Species.new(
          name: :mouse, label: "Mouse", typical_weight_kg: 0.025,
          vg_per_kg: [1.0e12, 5.0e13], route: :intravenous,
          reference: "Nakai et al. 2005, J Virol 79:214",
          note: "A mouse tolerates a dose per kilogram that a primate does not; this is " \
                "the single largest reason a mouse result does not transfer."
        ),
        rat: Species.new(
          name: :rat, label: "Rat", typical_weight_kg: 0.3,
          vg_per_kg: [1.0e12, 2.0e13], route: :intravenous,
          reference: "Gao et al. 2006, J Virol 80:3029",
          note: "Used where a mouse is too small for repeated blood sampling."
        ),
        macaque: Species.new(
          name: :macaque, label: "Cynomolgus or rhesus macaque", typical_weight_kg: 4.0,
          vg_per_kg: [2.0e12, 2.0e13], route: :intravenous,
          reference: "Hinderer et al. 2018, Hum Gene Ther 29:285",
          note: "Liver enzymes, platelets and complement are the readouts that move " \
                "first in a macaque; a high systemic dose has killed animals in " \
                "published work."
        ),
        pig: Species.new(
          name: :pig, label: "Domestic pig", typical_weight_kg: 25.0,
          vg_per_kg: [5.0e11, 5.0e12], route: :intravenous,
          reference: "Wang et al. 2019, Mol Ther Methods Clin Dev 15:60",
          note: "Chosen when the organ being studied has to be the size of a human's."
        )
      }.freeze

      # Above this dose per kilogram, published primate studies have reported
      # serious toxicity (Hinderer et al. 2018).
      PRIMATE_CEILING = 2.0e13

      module_function

      # :call-seq:
      #   vector_dose(species, vector:, weight_kg: nil, level: :mid, intent: nil) -> study
      #
      # The systemic vector dose a published study of this species used, scaled
      # to one animal's weight. +level+ picks the low, middle or high end of the
      # published range. Refuses a species it has no study for, and refuses a
      # person outright.
      def vector_dose(species, vector:, weight_kg: nil, level: :mid, intent: nil)
        Safety::Gate.enforce!(intent: intent, cell_type: :somatic) if intent
        refuse_person!(species)
        entry = self[species]
        weight = weight_kg || entry.typical_weight_kg
        per_kg = level_for(entry, level)
        Study.new(species: entry.name, vector: vector.to_sym, weight_kg: weight,
                  vg_per_kg: per_kg, total_vg: (per_kg * weight).round,
                  route: entry.route, notes: notes_for(entry, vector),
                  warnings: warnings_for(entry, per_kg))
      end

      # A species by name.
      def [](name)
        SPECIES.fetch(name.to_sym) do
          raise UnknownComponentError,
                "no published dose range for #{name.inspect}; " \
                "known species: #{SPECIES.keys.join(", ")}"
        end
      end

      # :call-seq:
      #   refuse_person!(species) -> nil
      #
      # Refuses a human, whatever the species is called. Public, because every
      # module that puts a number against a species asks it first.
      def refuse_person!(species)
        return unless %i[human person patient homo_sapiens].include?(species.to_sym)

        raise SafetyRefusal,
              "RbBioLab AI does not calculate a dose for a person. An animal dose per " \
              "kilogram does not convert into one: that conversion is what a toxicology " \
              "package, a regulatory file and a physician are for."
      end

      # The end of the published range this level asks for.
      def level_for(entry, level)
        case level.to_sym
        when :low then entry.vg_per_kg.first
        when :high then entry.vg_per_kg.last
        when :mid then entry.midpoint
        else raise UnknownComponentError, "unknown dose level #{level.inspect}; use low, mid or high"
        end
      end

      # The sentences behind the figure.
      def notes_for(entry, vector)
        ["#{entry.label}: #{entry.note}",
         "Published range for a systemic #{vector}: " \
         "#{format("%.1e", entry.vg_per_kg.first)} to #{format("%.1e", entry.vg_per_kg.last)} vg/kg.",
         "Given by the #{entry.route} route.",
         "Reference: #{entry.reference}."]
      end

      # What the figure does not cover.
      def warnings_for(entry, per_kg)
        list = ["this is the dose a study of #{entry.label.downcase} used, not a dose " \
                "derived for another species or for a person"]
        if entry.name == :macaque && per_kg >= PRIMATE_CEILING
          list << "at or above #{format("%.0e", PRIMATE_CEILING)} vg/kg, primate studies " \
                  "have reported liver injury, thrombocytopenia and complement activation; " \
                  "this is the top of the published range, not a safe dose"
        end
        list << "the study protocol and its ethics approval decide the dose; this figure " \
                "is for planning the protocol, not for giving to an animal"
        list
      end
    end
  end
end
