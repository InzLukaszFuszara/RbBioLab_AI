# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require_relative "../errors"
require_relative "breeds"

module RbBioLab
  module Livestock
    # What an edited farm animal is, and what is still owed before it is a line.
    #
    # The published projects this module was written against all make the same
    # point in their own results: the first animals are founders. A zygote
    # injection gives an animal whose cells do not agree with each other, so the
    # ear biopsy, the tail biopsy and the gamete can carry three answers; the
    # line begins one generation later. This class states the route, what the
    # founder is, and the checks that are still outstanding.
    #
    #   plan = RbBioLab::Livestock::Founder.plan(:zygote_injection, species: :pig)
    #   plan.mosaic?          # => true
    #   plan.outstanding      # the list a project has to work through
    #
    # Nothing here is a prediction. No efficiency, no number of founders needed
    # and no timetable is given: those depend on the facility, and the published
    # figures differ by an order of magnitude between runs of the same protocol.
    class Founder
      # One way of getting an edit into an animal.
      class Route
        # [Symbol] the registry key.
        attr_reader :name
        # [String] what the route is called in the literature.
        attr_reader :title
        # [String] where the editing reagents go.
        attr_reader :target
        # [Boolean] whether the first animal is expected to be a mosaic.
        attr_reader :mosaic
        # [Array<String>] what this route makes easy.
        attr_reader :strengths
        # [Array<String>] what it makes hard.
        attr_reader :limits
        # [String] the published work this description follows.
        attr_reader :reference

        # :call-seq:
        #   Route.new(name:, title:, target:, mosaic:, strengths:, limits:, reference:) -> route
        #
        # Builds one immutable route entry. Founder.plan looks these up.
        def initialize(name:, title:, target:, mosaic:, strengths:, limits:, reference:)
          @name = name.to_sym
          @title = title.freeze
          @target = target.freeze
          @mosaic = mosaic
          @strengths = strengths.map(&:freeze).freeze
          @limits = limits.map(&:freeze).freeze
          @reference = reference.freeze
          freeze
        end

        # True when the first animal is expected to be a mosaic.
        def mosaic? = @mosaic

        # The entry as a Hash.
        def to_h
          { name: @name, title: @title, target: @target, mosaic: @mosaic,
            strengths: @strengths, limits: @limits, reference: @reference }
        end
      end

      # The plan for one route in one species.
      class Plan
        # [Route] the route chosen.
        attr_reader :route
        # [Breeds::Breed] the species it is run in.
        attr_reader :breed
        # [Array<String>] what has to be shown, in the order it can be shown.
        attr_reader :outstanding
        # [Array<String>] what this plan does not settle.
        attr_reader :notes

        # :call-seq:
        #   Plan.new(route:, breed:, outstanding:, notes: []) -> plan
        #
        # Builds the plan for one route in one species. Founder.plan makes these.
        def initialize(route:, breed:, outstanding:, notes: [])
          @route = route
          @breed = breed
          @outstanding = outstanding.map(&:freeze).freeze
          @notes = notes.map(&:freeze).freeze
          freeze
        end

        # True when the first animal is expected to be a mosaic.
        def mosaic? = @route.mosaic?

        # The headline a window prints.
        def summary
          "#{@breed.animal}, #{@route.title}: the first animal is " \
            "#{@route.mosaic? ? "a mosaic, not a genotype" : "clonal, one genotype"}; " \
            "#{@outstanding.length} things are still owed"
        end

        # The plan as a Hash.
        def to_h
          { route: @route.to_h, species: @breed.name, animal: @breed.animal,
            gestation_days: @breed.gestation_days, mosaic: mosaic?,
            outstanding: @outstanding, notes: @notes }
        end
      end

      # The routes this version describes.
      REGISTRY = {
        zygote_injection: Route.new(
          name: :zygote_injection, title: "injection into the zygote",
          target: "the one-cell embryo, cytoplasm or pronucleus", mosaic: true,
          strengths: ["No cell culture and no cloning step, so the animal develops normally.",
                      "Several embryos are treated at once, and littermates can be compared."],
          limits: ["The reagents outlive the first division, so the founder is a mosaic and " \
                   "one biopsy does not give its genotype.",
                   "The edit is found after the animal exists: nothing can be selected first.",
                   "Unintended insertions at the cut site are found in the same reading as the " \
                   "intended deletion, because both are read off the founder."],
          reference: "Burkard et al. 2017, PLoS Pathogens 13(2):e1006206, pigs from injected zygotes"
        ),
        primordial_germ_cells: Route.new(
          name: :primordial_germ_cells, title: "edited primordial germ cells",
          target: "cultured germ-line precursors put back into a host embryo", mosaic: true,
          strengths: ["The cells are genotyped, cloned and characterised before any animal " \
                      "exists, so the intended genotype is known in advance.",
                      "Only the germ line is edited, so the founder's own tissues are not at issue."],
          limits: ["The founder is a germ-line chimaera: it does not carry the edit itself and " \
                   "has to be bred to show anything.",
                   "The route exists in the bird and is not available in the mammals here."],
          reference: "Koslova et al. 2020, PNAS 117(4):2108-2112, chickens from edited PGCs"
        ),
        somatic_cell_transfer: Route.new(
          name: :somatic_cell_transfer, title: "somatic-cell nuclear transfer",
          target: "a cultured cell line, then a reconstructed embryo", mosaic: false,
          strengths: ["The cell line is sequenced before transfer, so the founder's genotype is " \
                      "known and uniform.",
                      "A clean clone can be chosen out of many, including for a knock-in."],
          limits: ["Cloning itself costs pregnancies and calves, and that cost is the animal's.",
                   "A culture artefact in the donor cell is carried into every cell of the animal.",
                   "The construct, and any vector backbone with it, has to be shown absent in " \
                   "the clone, not assumed absent."],
          reference: "Richt et al. 2007, Nature Biotechnology 25(1):132-138, PRNP-null cattle"
        )
      }.freeze

      # What every plan says, whatever route it describes.
      STANDING_NOTES = [
        "A founder is not a line. A line exists once the edit has gone through the germ line " \
        "and segregated in the next generation.",
        "A mosaic founder's genotype differs between tissues, so the tissue each result came " \
        "from travels with the result.",
        "No editing efficiency, no number of founders and no timetable is given here: the " \
        "published figures for one protocol differ several-fold between runs.",
        "Nothing in this plan is a welfare assessment or an approval, and none of it is a " \
        "statement about what may be done with the animals."
      ].freeze

      class << self
        # :call-seq:
        #   Founder.plan(route, species:) -> Plan
        #
        # The plan for one route in one farm species. The species must be one of
        # the farm species this module serves; any other is refused by name.
        def plan(route, species:)
          entry = REGISTRY.fetch(route.to_s.downcase.to_sym) do
            raise UnknownComponentError,
                  "unknown route #{route.inspect}; known: #{REGISTRY.keys.join(", ")}"
          end
          breed = Breeds.require_farm!(species)
          Plan.new(route: entry, breed: breed, outstanding: outstanding(entry, breed),
                   notes: STANDING_NOTES)
        end

        # Every route this version describes.
        def routes = REGISTRY.values

        private

        # What the days of one generation are called in this species.
        def period(breed) = breed.name == :chicken ? "incubation" : "gestation"

        # What is owed before the work has a line, in the order it can be shown.
        def outstanding(route, breed)
          first = if route.mosaic?
                    ["Genotype more than one tissue of the founder: a single biopsy is one " \
                     "sample of a mosaic."]
                  else
                    ["Sequence the donor cell line itself, before transfer, and keep that read " \
                     "as the founder's genotype of record."]
                  end
          first + [
            "Sequence the whole target region, not just across the junction: an insertion at " \
            "the cut site reads as the intended product on a size check alone.",
            "Show the editing reagents and any vector sequence are gone, by sequence and not " \
            "by assumption.",
            "Breed the founder and genotype the offspring: transmission is the only evidence " \
            "the germ line carries the edit.",
            "Show the edit segregates as one locus in that generation; a second integration " \
            "shows up here and nowhere earlier.",
            "Keep the off-target list from the design and check it in the founder and in the " \
            "transmitting offspring.",
            "Record the #{breed.gestation_days} days of #{period(breed)} per generation in " \
            "the plan, so the programme is read in generations and not in weeks."
          ]
        end
      end
    end
  end
end
