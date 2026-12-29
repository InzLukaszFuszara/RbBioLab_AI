# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require_relative "../errors"
require_relative "animal"

module RbBioLab
  module Delivery
    # Where a vector goes in an animal after it is given, as far as published
    # work says and no further.
    #
    #   report = RbBioLab::Delivery::Biodistribution.report(:AAV8, route: :intravenous,
    #                                                       species: :mouse)
    #   report.tissues     # the tissues the study found it in, strongest first
    #   report.caveats     # what the study cannot tell you
    #
    # Two rules shape this module, and they are the reason it is useful rather
    # than decorative.
    #
    # It prints no quantitative tissue number of its own. Vector genome copies
    # per cell or per microgram of DNA depend on the serotype, the dose, the
    # route, the animal, the age, the assay and the time point, and a figure
    # carried over from a paper into another programme's slide is wrong in a
    # way nobody can see. What the module gives is the distribution pattern a
    # study reported, with the species, route, time point and citation attached.
    # For numbers, pass your own measurements to +measured+ and get them back
    # with their denominator and nothing added.
    #
    # And it refuses a person, as every dosing path in RbBioLab AI does. A
    # human biodistribution figure is the first half of a human dose, and this
    # project does not calculate one.
    module Biodistribution
      # One tissue a study reported, with how strongly it was found there.
      Tissue = Struct.new(:name, :rank, :note, keyword_init: true)

      # What a study reported, and what it cannot answer.
      Report = Struct.new(:vector, :route, :species, :tissues, :reference, :measured_what,
                          :time_point, :caveats, :notes, keyword_init: true) do
        # The tissues in the order the study found them, strongest first.
        def order = tissues.map(&:name)

        # True when the study measured vector genomes rather than expression.
        def genomes? = measured_what.include?("vector genomes")
      end

      # The distribution patterns, by vector, route and species. Each entry is
      # the pattern one body of published work reported — an order, not a set
      # of values, because the values belong to the study that measured them.
      PATTERNS = {
        %i[AAV8 intravenous mouse] => {
          tissues: [["liver", "by far the strongest, in every published mouse study"],
                    ["heart", "well transduced"], ["skeletal muscle", "well transduced"],
                    ["pancreas", "detectable"], ["kidney", "detectable"],
                    ["gonads", "detectable; the reason a systemic study samples them"]],
          reference: "Zincarelli et al. 2008, Mol Ther 16:1073 (serotype comparison in mouse)",
          measured_what: "vector genomes and reporter expression",
          time_point: "weeks after a single intravenous dose"
        },
        %i[AAV9 intravenous mouse] => {
          tissues: [["liver", "strong"], ["heart", "strong"], ["skeletal muscle", "strong"],
                    ["brain", "crosses the blood-brain barrier in the neonate above all"],
                    ["spinal cord", "reached systemically"],
                    ["gonads", "detectable; sampled for that reason"]],
          reference: "Foust et al. 2009, Nat Biotechnol 27:59; Zincarelli et al. 2008",
          measured_what: "vector genomes and reporter expression",
          time_point: "weeks after a single intravenous dose"
        },
        %i[AAV9 intravenous macaque] => {
          tissues: [["liver", "strong"], ["heart", "strong"],
                    ["spinal cord", "motor neurons reached in the published primate work"],
                    ["brain", "reached, less than in the neonatal mouse"],
                    ["dorsal root ganglia", "a site of toxicity findings, not only of transfer"]],
          reference: "Bevan et al. 2011, Mol Ther 19:1971; Hinderer et al. 2018, Hum Gene Ther " \
                     "29:285 (dorsal root ganglion and hepatic findings)",
          measured_what: "vector genomes and histology",
          time_point: "weeks after a single intravenous dose"
        },
        %i[AAV5 intravenous mouse] => {
          tissues: [["liver", "strong"], ["lung", "transduced"], ["heart", "lower than AAV8"]],
          reference: "Zincarelli et al. 2008, Mol Ther 16:1073",
          measured_what: "vector genomes and reporter expression",
          time_point: "weeks after a single intravenous dose"
        },
        %i[AAV6 intramuscular mouse] => {
          tissues: [["injected muscle", "the bulk of the dose stays here"],
                    ["draining lymph node", "drainage, not transduction"],
                    ["liver", "a leak from the injection site, dose dependent"]],
          reference: "Gregorevic et al. 2004, Nat Med 10:828",
          measured_what: "vector genomes and reporter expression",
          time_point: "weeks after a single intramuscular dose"
        },
        %i[LNP intravenous mouse] => {
          tissues: [["liver", "the default destination of an ionisable LNP, by ApoE " \
                              "adsorption and LDL-receptor uptake"],
                    ["spleen", "second"], ["lung", "minor unless the lipid is retargeted"]],
          reference: "Akinc et al. 2010, Mol Ther 18:1357 (ApoE-dependent hepatic uptake)",
          measured_what: "nucleic-acid delivery and knockdown",
          time_point: "hours to days after a single intravenous dose"
        },
        %i[LNP intravenous macaque] => {
          tissues: [["liver", "the destination in the published primate work"],
                    ["spleen", "second"]],
          reference: "Published primate LNP studies; see Delivery::Animal for the doses " \
                     "those studies used",
          measured_what: "editing in liver tissue",
          time_point: "days to weeks after a single intravenous dose"
        },
        %i[gold intramuscular mouse] => {
          tissues: [["injected muscle", "the particle does not travel; it acts where it " \
                                        "is injected"]],
          reference: "Lee et al. 2017, Nat Biomed Eng 1:889",
          measured_what: "editing at the injection site",
          time_point: "days to weeks after a single local injection"
        }
      }.freeze

      # Said with every report, because each of these has misled a programme.
      CAVEATS = [
        "A tissue that was not sampled is not a tissue the vector did not reach.",
        "Vector genomes in a tissue are not expression in it, and expression is not a " \
        "therapeutic effect.",
        "The pattern belongs to the species, the route, the dose and the age of the " \
        "animals in that study; none of it transfers to another species.",
        "RbBioLab AI does not scale a distribution between species and does not " \
        "calculate anything for a person."
      ].freeze

      # The orders a pattern can be reported in, strongest first.
      RANKS = %i[first second third fourth fifth sixth].freeze

      module_function

      # :call-seq:
      #   Biodistribution.report(vector, route:, species:) -> report
      #
      # What published work found, for this vector by this route in this
      # species. Raises SafetyRefusal for a human species, and Error where no
      # study is on record — an unlisted combination gets no pattern invented
      # for it.
      def report(vector, route: :intravenous, species: :mouse)
        Animal.refuse_person!(species)
        key = [normalise(vector), route.to_s.downcase.to_sym, species.to_s.downcase.to_sym]
        entry = PATTERNS[key] or raise Error, no_study(key)
        Report.new(vector: key[0], route: key[1], species: key[2], tissues: tissues_of(entry),
                   reference: entry[:reference], measured_what: entry[:measured_what],
                   time_point: entry[:time_point], caveats: CAVEATS,
                   notes: ["No quantitative value is printed here. Pass your own " \
                           "measurements to #measured."]).freeze
      end

      # :call-seq:
      #   Biodistribution.measured(rows, species:, unit: "vg/ug DNA") -> hash
      #
      # Your own tissue measurements, reported with their denominator and
      # nothing added: the share each tissue holds of the total measured, the
      # tissues you sampled, and the reminder that the ones you did not sample
      # are missing from every share. +rows+ maps a tissue name to a value.
      def measured(rows, species: :mouse, unit: "vg/ug DNA")
        Animal.refuse_person!(species)
        raise Error, "give at least one tissue measurement" if rows.nil? || rows.empty?

        values = rows.transform_keys(&:to_s).transform_values { |value| Float(value) }
        total = values.values.sum
        raise Error, "the measurements sum to zero" if total.zero?

        { species: species.to_s.downcase.to_sym, unit: unit, total: total,
          sampled: values.keys,
          shares: values.transform_values { |value| (value / total).round(4) },
          notes: ["Each share is of the #{values.length} tissue(s) you sampled, not of " \
                  "the animal.",
                  "A tissue you did not sample is absent from every share above.",
                  *CAVEATS] }
      end

      # :call-seq:
      #   Biodistribution.studied -> array
      #
      # Every vector, route and species combination a study is on record for.
      def studied
        PATTERNS.keys.map do |vector, route, species|
          { vector: vector, route: route, species: species }
        end
      end

      # The tissues of one pattern, ranked in the order the study found them.
      def tissues_of(entry)
        entry[:tissues].each_with_index.map do |(name, note), index|
          Tissue.new(name: name, rank: RANKS[index] || :lower, note: note).freeze
        end
      end

      # The error for a combination nothing is on record for.
      def no_study(key)
        "no published distribution on record for #{key[0]} by #{key[1]} in #{key[2]}; " \
          "RbBioLab AI does not infer one from a different species or route"
      end

      # Vector names as the catalogue spells them.
      def normalise(vector)
        name = vector.to_s
        return name.upcase.to_sym if name.match?(/\Aaav\d+\z/i)

        name.downcase == "lnp" ? :LNP : name.downcase.to_sym
      end
    end
  end
end
