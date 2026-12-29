# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require_relative "../errors"
require_relative "../translate"
require_relative "milestone"

module RbBioLab
  module Translate
    # How long a programme takes, and what it costs — as far as either can be
    # said honestly.
    #
    #   span = RbBioLab::Translate::Estimate.duration(%i[lead_selection safety_studies])
    #   span[:months]   # a range, never a single number
    #   RbBioLab::Translate::Estimate.cost(quotes: { manufacturing: 1_400_000 })
    #
    # Two kinds of number live here and they are not the same kind at all.
    #
    # A statutory clock is a fact: the European assessment of a clinical-trial
    # application runs to days fixed in Regulation (EU) No 536/2014, and an IND
    # takes effect thirty days after the FDA receives it unless the agency says
    # otherwise. Those are printed as they stand.
    #
    # Everything else is a planning range, wide on purpose, and the module
    # refuses to collapse a range into a figure. For money it goes further: it
    # prints no cost it was not given. A gene-therapy budget depends on the
    # process, the scale and the organisations doing the work, and a number
    # invented here would be quoted back as though someone had checked it. Pass
    # the quotes you hold and the module adds them up, names what is still
    # unpriced, and declines to total a programme with gaps in it.
    module Estimate
      # Planning ranges, in months, for the work at each milestone.
      DURATIONS = {
        target_selection: { months: (3..9), basis: "design and classification work" },
        lead_selection: { months: (6..18),
                          basis: "guide screening, off-target assays and repair analysis " \
                                 "in the target cell type" },
        proof_of_concept: { months: (9..24),
                            basis: "an animal study with a phenotypic endpoint, including " \
                                   "breeding and follow-up" },
        safety_studies: { months: (12..24),
                          basis: "GLP toxicology with its pathology, plus tumorigenicity " \
                                 "where it applies" },
        manufacturing: { months: (12..24),
                         basis: "process development, an engineering run and a GMP batch " \
                                "with release testing" },
        regulatory: { months: (3..9),
                      basis: "dossier assembly, the committee's opinion and the " \
                             "authority's assessment clock" },
        first_in_human: { months: (12..36),
                          basis: "recruitment, dosing and the protocol's follow-up" }
      }.freeze

      # Clocks fixed in law, in days. These are the statute, not an estimate.
      CLOCKS = {
        eu_validation: { days: 10, basis: "Regulation (EU) No 536/2014, Article 5: " \
                                          "validation of the application" },
        eu_part_one: { days: 45, basis: "Regulation (EU) No 536/2014, Article 6: the " \
                                        "Part I assessment report, extendable by a " \
                                        "request for information" },
        eu_part_two: { days: 45, basis: "Regulation (EU) No 536/2014, Article 7: the " \
                                        "Part II assessment by each member state" },
        eu_decision: { days: 5, basis: "Regulation (EU) No 536/2014, Article 8: " \
                                       "notification of the decision" },
        us_ind: { days: 30, basis: "21 CFR 312.40: an IND takes effect 30 days after " \
                                   "the FDA receives it, unless it is placed on hold" }
      }.freeze

      # What the planning ranges are, and are not.
      BASIS = ["The month ranges are planning ranges, wide on purpose, not a schedule.",
               "The day counts are statutory clocks and are cited to their article.",
               "RbBioLab AI prints no cost it was not given: a programme budget comes " \
               "from the organisations that will do the work."].freeze

      # A span of work.
      Span = Struct.new(:milestones, :months, :serial_months, :clocks, :basis, :note,
                        keyword_init: true)

      # A costing, with its holes named.
      Costing = Struct.new(:priced, :unpriced, :total, :currency, :note, keyword_init: true) do
        # True only when every stage asked about carries a quote.
        def complete? = unpriced.empty?
      end

      module_function

      # :call-seq:
      #   Estimate.duration(milestones = nil, parallel: true) -> span
      #
      # How long a set of milestones takes. With +parallel+ the dependency
      # chain decides: manufacturing runs beside the biology, so the span is
      # the longest path and not the sum. The serial figure is given too,
      # because a programme with one team usually gets that one.
      def duration(milestones = nil, parallel: true)
        names = Array(milestones || Milestone.path.map(&:name)).map { |n| Milestone.find(n).name }
        ranges = names.map { |name| range_for(name) }
        serial = sum_of(ranges)
        Span.new(milestones: names, months: parallel ? longest_path(names) : serial,
                 serial_months: serial, clocks: CLOCKS, basis: BASIS,
                 note: "A range is the answer here; a single number would be a guess " \
                       "wearing a suit.").freeze
      end

      # :call-seq:
      #   Estimate.range(milestone) -> range
      #
      # The planning range for one milestone, in months.
      def range_for(milestone)
        name = Milestone.find(milestone).name
        DURATIONS.fetch(name)[:months]
      end

      # :call-seq:
      #   Estimate.cost(quotes:, stages: nil, currency: "EUR") -> costing
      #
      # Add up the quotes you hold. A stage with no quote is reported as
      # unpriced, and the total stays +nil+ while any stage is unpriced,
      # because a partial sum read as a programme cost is worse than no sum.
      def cost(quotes:, stages: nil, currency: "EUR")
        wanted = Array(stages || quotes.keys).map { |name| Milestone.find(name).name }
        priced = wanted.filter_map do |name|
          value = quotes[name] || quotes[name.to_s]
          [name, value] if value
        end.to_h
        unpriced = wanted - priced.keys
        Costing.new(priced: priced, unpriced: unpriced,
                    total: unpriced.empty? ? priced.values.sum : nil, currency: currency,
                    note: cost_note(unpriced)).freeze
      end

      # The sentence that goes with a costing.
      def cost_note(unpriced)
        if unpriced.empty?
          return "Every stage asked about carries a quote; the total is the sum of them " \
                 "and of nothing else."
        end

        "No total: #{unpriced.join(", ")} #{unpriced.one? ? "has" : "have"} no quote, and " \
          "RbBioLab AI does not invent one. Ask the CDMO and the CRO."
      end

      # The sum of several ranges, as a range.
      def sum_of(ranges)
        return (0..0) if ranges.empty?

        (ranges.sum(&:first)..ranges.sum(&:last))
      end

      # The longest dependency path through the milestones given, which is the
      # shortest a programme can run them in.
      def longest_path(names)
        set = names.to_a
        paths = names.map { |name| chain_months(name, set) }
        (paths.map(&:first).max..paths.map(&:last).max)
      end

      # The months along one milestone's chain of prerequisites.
      def chain_months(name, set)
        needs = Milestone.find(name).needs.select { |need| set.include?(need) }
        own = range_for(name)
        return own if needs.empty?

        behind = needs.map { |need| chain_months(need, set) }
        low = own.first + behind.map(&:first).max
        high = own.last + behind.map(&:last).max
        (low..high)
      end
    end
  end
end
