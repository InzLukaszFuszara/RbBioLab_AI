# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require_relative "../errors"
require_relative "gate"
require_relative "jurisdiction"

module RbBioLab
  module Safety
    # The development programme: what has to exist, in what order, before a
    # somatic editing product can be given to a person in a trial.
    #
    #   plan = RbBioLab::Safety::Programme.plan(:eu)
    #   plan.stages.map(&:name)   # => [:non_clinical, :manufacturing, :cmc, :submission, ...]
    #   plan.stage(:cmc).outputs  # what that stage produces
    #
    # The stages are the same work on both sides of the Atlantic, submitted
    # under different names: a clinical trial application in the European Union
    # under Regulation (EU) No 536/2014, an investigational new drug
    # application in the United States under 21 CFR Part 312. Where the two
    # differ, the difference is in the entry, not in the evidence.
    #
    # This is a map of what is required, not a schedule and not an assurance.
    # RbBioLab AI cannot tell anyone that their package is sufficient; a
    # regulator decides that.
    module Programme
      # One stage of the programme.
      Stage = Struct.new(:order, :name, :label, :outputs, :standard, :note, keyword_init: true)

      # The stages, in the order their evidence is produced.
      STAGES = [
        { name: :non_clinical, label: "Non-clinical evidence",
          outputs: ["proof of concept in a relevant model",
                    "biodistribution of the vector or particle",
                    "off-target assessment by a measured assay, not prediction alone",
                    "toxicology in a relevant species"],
          standard: "OECD Principles of Good Laboratory Practice; in the United States " \
                    "21 CFR Part 58",
          note: "The toxicology that supports a first dose is done to GLP; the discovery " \
                "work behind it is not, and the file says which is which." },
        { name: :manufacturing, label: "Manufacturing",
          outputs: ["a defined process", "qualified facility and equipment",
                    "process validation", "comparability where the process changed"],
          standard: "EudraLex Volume 4, Part IV: GMP for advanced therapy medicinal " \
                    "products; in the United States 21 CFR Parts 210 and 211",
          note: "For an ATMP the process is a large part of the product, which is why " \
                "a process change needs a comparability exercise." },
        { name: :cmc, label: "Chemistry, manufacturing and controls",
          outputs: ["identity, purity and potency assays",
                    "a potency assay that measures editing, not only protein",
                    "stability data", "batch-release specification with its limits"],
          standard: "ICH Q6B and the ATMP guidelines; EMA guideline on quality, " \
                    "non-clinical and clinical aspects of gene therapy medicinal products",
          note: "The batch-release specification is where the editing rate becomes a " \
                "number a batch passes or fails on." },
        { name: :submission, label: "Trial application",
          outputs: ["the application dossier", "the investigator's brochure",
                    "the protocol and the consent documents"],
          standard: "Regulation (EU) No 536/2014 through CTIS; in the United States " \
                    "an IND under 21 CFR Part 312",
          note: "In the European Union the assessment is one procedure with the member " \
                "states concerned; in the United States the IND takes effect 30 days " \
                "after submission unless the FDA places it on hold." },
        { name: :first_in_human, label: "First in human",
          outputs: ["dose escalation plan with a justified starting dose",
                    "stopping rules", "safety monitoring and an independent committee"],
          standard: "EMA guideline on first-in-human and early clinical trials",
          note: "The starting dose comes from the non-clinical package. RbBioLab AI " \
                "does not calculate it." },
        { name: :follow_up, label: "Long-term follow-up",
          outputs: ["follow-up plan with its duration",
                    "insertion-site monitoring where the vector integrates",
                    "registry of treated patients"],
          standard: "EMA guideline on follow-up of patients administered with gene " \
                    "therapy medicinal products; FDA guidance asks for up to 15 years",
          note: "An integrating vector is followed for years, which is a commitment " \
                "made at the start, not at the end." }
      ].freeze

      # The routes the programme can be submitted under.
      ROUTES = {
        eu: { label: "European Union",
              entry: "clinical trial application under Regulation (EU) No 536/2014",
              expedited: ["PRIME scheme at the EMA for a medicine addressing an unmet need"] },
        us: { label: "United States",
              entry: "investigational new drug application under 21 CFR Part 312",
              expedited: ["Regenerative Medicine Advanced Therapy (RMAT) designation under " \
                          "section 506(g) of the FD&C Act, added by the 21st Century Cures " \
                          "Act", "Fast Track, Breakthrough Therapy, Priority Review"] }
      }.freeze

      # Said with every plan.
      DISCLAIMER = "This is what a programme has to produce, not a schedule and not an " \
                   "assurance that a package is sufficient. The regulator decides that."

      # A programme plan.
      Plan = Struct.new(:route, :label, :entry, :expedited, :stages, :notes, :statement,
                        keyword_init: true) do
        # One stage by name. Raises Error for a stage the plan does not have.
        def stage(name)
          stages.find { |candidate| candidate.name == name.to_s.to_sym } or
            raise Error, "unknown stage #{name.inspect}"
        end

        # Everything the whole programme produces, in order.
        def outputs = stages.flat_map(&:outputs)
      end

      module_function

      # :call-seq:
      #   Programme.plan(route) -> plan
      #
      # The programme for a route. Raises Error for a route it does not map.
      def plan(route)
        route = route.to_s.downcase.to_sym
        entry = ROUTES[route] or raise Error, "no programme map for #{route.inspect}"
        Plan.new(
          route: route, label: entry[:label], entry: entry[:entry],
          expedited: entry[:expedited], stages: stages, notes: [DISCLAIMER],
          statement: RESEARCH_USE_ONLY
        ).freeze
      end

      # The stages, built once and frozen.
      def stages
        @stages ||= STAGES.each_with_index.map do |stage, index|
          Stage.new(order: index + 1, **stage).freeze
        end.freeze
      end
    end
  end
end
