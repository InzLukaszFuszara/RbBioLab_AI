# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require_relative "../errors"
require_relative "../delivery"

module RbBioLab
  module Delivery
    # Planning an AAV: which serotype reaches the tissue, whether the cargo
    # fits, and what to do when it does not.
    #
    #   plan = RbBioLab::Delivery::Aav.plan(4_900, tissue: :liver)
    #   plan.serotype.name   # => :AAV8
    #   plan.strategy        # => :split_intein
    #
    # The packaging limit is the one constraint that cannot be argued with: the
    # genome is about 4.7 kb including both ITRs, and a vector that is over it
    # packages truncated genomes rather than failing loudly, which is why
    # RbBioLab AI reports the overflow in bases rather than as a yes or no.
    module Aav
      # A serotype and what is known about where it goes.
      Serotype = Struct.new(:name, :tissues, :route, :seroprevalence, :reference, :note,
                            keyword_init: true)

      # The serotypes RbBioLab AI plans with. Seroprevalence is the fraction of
      # adults with neutralising antibodies, which decides whether a systemic
      # dose reaches anything at all.
      SEROTYPES = {
        AAV1: Serotype.new(name: :AAV1, tissues: %i[muscle cns], route: :local,
                           seroprevalence: 0.5,
                           reference: "Zincarelli et al. 2008, Mol Ther 16:1073",
                           note: "Strong in skeletal muscle after local injection."),
        AAV2: Serotype.new(name: :AAV2, tissues: %i[retina cns], route: :local,
                           seroprevalence: 0.6,
                           reference: "Zincarelli et al. 2008, Mol Ther 16:1073",
                           note: "The original serotype; subretinal injection is " \
                                 "the route with an approved product behind it."),
        AAV5: Serotype.new(name: :AAV5, tissues: %i[airway liver cns], route: :local,
                           seroprevalence: 0.4,
                           reference: "Zincarelli et al. 2008, Mol Ther 16:1073",
                           note: "Lowest seroprevalence of the common serotypes."),
        AAV6: Serotype.new(name: :AAV6, tissues: %i[muscle hspc], route: :ex_vivo,
                           seroprevalence: 0.4,
                           reference: "Wang et al. 2015, Nat Biotechnol 33:1256",
                           note: "The standard donor vector for editing blood stem " \
                                 "cells ex vivo, usually with an RNP."),
        AAV8: Serotype.new(name: :AAV8, tissues: %i[liver muscle], route: :systemic,
                           seroprevalence: 0.4,
                           reference: "Nakai et al. 2005, J Virol 79:214",
                           note: "The liver workhorse after an intravenous dose."),
        AAV9: Serotype.new(name: :AAV9, tissues: %i[cns heart muscle liver], route: :systemic,
                           seroprevalence: 0.5,
                           reference: "Foust et al. 2009, Nat Biotechnol 27:59",
                           note: "Crosses the blood–brain barrier in infants, which " \
                                 "is what an approved spinal muscular atrophy " \
                                 "product relies on."),
        AAVrh10: Serotype.new(name: :AAVrh10, tissues: %i[cns liver], route: :systemic,
                              seroprevalence: 0.2,
                              reference: "Hu et al. 2010, Hum Gene Ther 21:1623",
                              note: "A rhesus serotype, so human antibodies are rarer.")
      }.freeze

      # The genome a capsid packages, both ITRs included. Past this the vector
      # packages truncated genomes rather than failing.
      PACKAGING_LIMIT = 4_700

      # The length of one inverted terminal repeat, which the cargo shares the
      # genome with.
      ITR_LENGTH = 145

      # How much cargo is left once both ITRs are counted.
      CARGO_LIMIT = PACKAGING_LIMIT - (2 * ITR_LENGTH)

      # Overhead of a split-intein pair: the two inteins and the second ITR
      # pair, which is what a dual-vector strategy costs.
      INTEIN_OVERHEAD = 400

      # A finished plan.
      Plan = Struct.new(:serotype, :cargo_length, :strategy, :vectors, :overflow, :notes,
                        :warnings, keyword_init: true) do
        # True when the cargo fits one capsid.
        def fits? = strategy == :single_vector

        # How many capsids the plan needs.
        def vector_count = vectors
      end

      module_function

      # :call-seq:
      #   plan(cargo_length, tissue:, serotype: nil, route: nil) -> plan
      #
      # Plans an AAV for +cargo_length+ bases going to +tissue+. The serotype
      # is chosen from the tissue unless one is named; the strategy follows
      # from whether the cargo fits.
      def plan(cargo_length, tissue:, serotype: nil, route: nil)
        chosen = serotype ? self[serotype] : serotype_for(tissue, route)
        overflow = cargo_length - CARGO_LIMIT
        strategy = strategy_for(overflow)
        Plan.new(serotype: chosen, cargo_length: cargo_length, strategy: strategy,
                 vectors: strategy == :single_vector ? 1 : 2, overflow: [overflow, 0].max,
                 notes: notes_for(chosen, strategy),
                 warnings: warnings_for(chosen, cargo_length, overflow, tissue))
      end

      # A serotype by name.
      def [](name)
        SEROTYPES.fetch(name.to_sym) do
          raise UnknownComponentError, "unknown AAV serotype #{name.inspect}"
        end
      end

      # The serotypes that reach a tissue, rarest antibodies first.
      def for_tissue(tissue, route = nil)
        SEROTYPES.values.select do |serotype|
          serotype.tissues.include?(tissue.to_sym) && (route.nil? || serotype.route == route.to_sym)
        end.sort_by(&:seroprevalence)
      end

      # The serotype RbBioLab AI would use for a tissue.
      def serotype_for(tissue, route = nil)
        for_tissue(tissue, route).first or
          raise UnknownComponentError,
                "no serotype in the catalogue reaches #{tissue}#{" by #{route}" if route}"
      end

      # What to do about a cargo of this size.
      def strategy_for(overflow)
        return :single_vector if overflow <= 0
        return :split_intein if overflow <= CARGO_LIMIT - INTEIN_OVERHEAD

        :too_large
      end

      # The sentences that justify the plan.
      def notes_for(serotype, strategy)
        notes = ["#{serotype.name}: #{serotype.note}", "Reference: #{serotype.reference}.",
                 "Neutralising antibodies in about #{(serotype.seroprevalence * 100).round} % " \
                 "of adults."]
        notes << strategy_note(strategy)
        notes.compact
      end

      # The sentence that explains the strategy.
      def strategy_note(strategy)
        case strategy
        when :single_vector
          "The cargo fits one capsid, so no split is needed."
        when :split_intein
          "The cargo goes in two capsids as split inteins, which reconstitute the " \
          "protein in the cell (Truong et al. 2015, Nucleic Acids Res 43:6450). " \
          "Both must reach the same cell, so the effective dose is lower."
        end
      end

      # What is still wrong with the plan.
      def warnings_for(serotype, cargo_length, overflow, tissue)
        list = []
        if overflow.positive?
          list << "the cargo is #{overflow} bases over what one capsid packages; " \
                  "an oversized vector packages truncated genomes rather than failing"
        end
        if strategy_for(overflow) == :too_large
          list << "no strategy here carries #{cargo_length} bases; use a smaller nuclease, " \
                  "a shorter promoter, or a different vector"
        end
        unless serotype.tissues.include?(tissue.to_sym)
          list << "#{serotype.name} is not catalogued as reaching #{tissue}"
        end
        if serotype.seroprevalence >= 0.5
          list << "about #{(serotype.seroprevalence * 100).round} % of adults carry " \
                  "neutralising antibodies to #{serotype.name}; screen before a systemic dose"
        end
        list
      end
    end
  end
end
