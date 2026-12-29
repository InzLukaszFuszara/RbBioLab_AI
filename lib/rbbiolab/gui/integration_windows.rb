# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require_relative "form"
require_relative "result"

module RbBioLab
  module Gui
    # The windows of the integration module, added in v2.12.0: the causal
    # chain, the disagreements along it, the two alleles read separately,
    # durability measured in parallel, and the threshold a phenotype needed.
    #
    # What these windows hold to:
    #
    # * **A gap is shown as a gap.** No level is filled in from the one above
    #   it, and the unmeasured levels are named on screen.
    # * **A disagreement is a finding**, and the window says what it points at
    #   and what would settle it — not which measurement is wrong, which is the
    #   user's judgement.
    # * **An arrow is not a mechanism.** Two levels moving together is
    #   consistent with the chain and with a third thing moving both, and the
    #   window says so even when everything agrees.
    # * **A per-allele reading is a phasing result first.** Where the reads
    #   were not phased the window says there is no allele to attribute
    #   anything to, rather than printing a ratio.
    # * **No threshold is fitted for a person.** The refusal is raised in the
    #   domain layer and shown here; no field in this window can turn it off.
    module IntegrationWindows
      # What each command asks for, and whether it can run without it.
      ASKS = {
        chain: { keys: %i[measurements cell_type], required: %i[cell_type] },
        disagree: { keys: %i[measurements cell_type], required: %i[cell_type] },
        allelic: { keys: %i[edited_allele other_allele allelic_kind phased],
                   required: %i[edited_allele other_allele] },
        verify: { keys: %i[levels time_points series], required: [] },
        threshold: { keys: %i[response model_system readout], required: %i[response] }
      }.freeze

      # Where leaving a field empty would otherwise answer for the user.
      DEFAULTS = { allelic: { allelic_kind: "expression" }, threshold: { readout: "expression" } }
                 .freeze

      module_function

      # Whether this module runs a command.
      def runs?(id) = ASKS.key?(id.to_sym)

      # What the window says is running while a command runs.
      def label(id)
        { chain: "The causal chain", disagree: "Where the levels disagree",
          allelic: "The two alleles apart", verify: "Does it hold, at three levels",
          threshold: "How much protein was needed" }.fetch(id.to_sym, id.to_s.capitalize)
      end

      # None of this work is long: the arithmetic is small and the writing is
      # the output.
      def long?(_id, _document) = false

      # The form a command's window shows, prefilled from what is open.
      def form(id, document)
        asks = ASKS.fetch(id.to_sym)
        form = Form.new(id.to_sym, asks[:keys], required: asks[:required])
        asks[:keys].each do |key|
          value = document[key] || DEFAULTS.dig(id.to_sym, key)
          form.set(key, value) unless value.nil?
        end
        form
      end

      # Carries out a command with what the form holds.
      def run(id, document, values, _token = nil)
        send("run_#{id}", document, values)
      rescue SafetyRefusal => e
        Result.refusal("Refused: #{label(id)}", e.reasons)
      end

      # +chain+: the levels, with the gaps named as gaps.
      def run_chain(_document, values)
        answer = Integration::Chain.build(values[:measurements] || {},
                                          cell_type: values[:cell_type].to_s)
        rows = answer[:levels].map do |level|
          [level[:label], level[:measured].nil? ? "—" : level[:measured].to_s,
           level[:direction], level[:measured_by]]
        end
        Result.table("#{answer[:measured].length} of #{rows.length} level(s) measured in " \
                     "#{answer[:cell_type]}, #{answer[:missing].length} not measured",
                     %w[LEVEL VALUE DIRECTION MEASURED_BY], rows, notes: answer[:notes])
      end

      # +disagree+: the findings, each with what it points at.
      def run_disagree(_document, values)
        answer = Integration::Disagreement.find(values[:measurements] || {},
                                                cell_type: values[:cell_type].to_s)
        rows = answer[:findings].map do |finding|
          [finding[:severity].to_s, finding[:statement], finding[:points_at],
           finding[:settled_by]]
        end
        Result.table(disagree_title(answer), %w[WEIGHT WHAT_DISAGREES POINTS_AT SETTLED_BY],
                     rows, notes: answer[:notes])
      end

      # The title says plainly whether anything disagreed.
      def disagree_title(answer)
        unless answer[:findings].empty?
          return "#{answer[:findings].length} disagreement(s) between the levels measured in " \
                 "#{answer[:cell_type]}"
        end
        if answer[:agreeing]
          return "The levels measured in #{answer[:cell_type]} agree, which is consistent with " \
                 "the chain rather than a demonstration of it"
        end

        "Not enough levels to disagree: one measurement is not a chain"
      end

      # +allelic+: the two alleles, with the phasing question first.
      def run_allelic(_document, values)
        answer = Integration::Allelic.assess(
          edited: values[:edited_allele], other: values[:other_allele],
          kind: values[:allelic_kind] || "expression", phased: values[:phased] ? true : false
        )
        rows = [["edited allele", answer[:edited].to_s,
                 "#{(answer[:edited_share] * 100).round} %"],
                ["other allele", answer[:other].to_s,
                 "#{((1 - answer[:edited_share]) * 100).round} %"]]
        Result.table(allelic_title(answer), %w[ALLELE VALUE SHARE], rows,
                     notes: answer[:notes] + answer[:requirements])
      end

      # The title leads with the phasing, because without it there is no
      # per-allele result at all.
      def allelic_title(answer)
        return "The reads were not phased, so there is no allele to attribute this to" unless
          answer[:phased]

        answer[:reading].capitalize
      end

      # +verify+: the parallel plan, or what a finished series says.
      def run_verify(_document, values)
        return verify_series(values) unless Array(values[:series]).empty?

        answer = Integration::Verification.plan(
          levels: if Array(values[:levels]).empty?
                    %w[methylation transcript protein]
                  else
                    Array(values[:levels])
                  end,
          time_points: if Array(values[:time_points]).empty?
                         [0, 14, 28]
                       else
                         Array(values[:time_points])
                       end
        )
        rows = answer[:levels].map { |level| [level[:label], level[:measured_by]] }
        Result.table("#{answer[:parallel]} level(s) in parallel at days " \
                     "#{answer[:time_points].join(", ")}" \
                     "#{" — not enough for a durability answer" unless answer[:enough]}",
                     %w[LEVEL MEASURED_BY], rows, notes: answer[:notes])
      end

      # What a finished series says, level by level.
      def verify_series(values)
        series = values[:series].transform_values { |value| value.to_s.split("|") }
        answer = Integration::Verification.read(series)
        rows = answer[:holding].map do |level, holding|
          [level.to_s, answer[:levels][level].join(" → "),
           if holding.nil?
             "one time point"
           else
             holding ? "held" : "moved"
           end]
        end
        title = if answer[:divergent]
                  "The levels diverge: one held and another moved"
                else
                  "The levels measured here moved together"
                end
        Result.table(title, %w[LEVEL SERIES WHAT_IT_DID], rows, notes: answer[:notes])
      end

      # +threshold+: the protein level the readout turned at, in the system
      # measured.
      def run_threshold(_document, values)
        answer = Integration::Threshold.fit(
          values[:response] || {}, system: values[:model_system].to_s,
                                   readout: if values[:readout].to_s.empty?
                                              "the readout"
                                            else
                                              values[:readout]
                                            end
        )
        rows = answer[:points].map { |level, value| [level.to_s, value.to_s] }
        Result.table(threshold_title(answer), %w[PROTEIN READOUT], rows, notes: answer[:notes])
      end

      # The title names the system, because the threshold belongs to it.
      def threshold_title(answer)
        return "No threshold found across these points in #{answer[:system]}" if
          answer[:threshold].nil?

        "In #{answer[:system]}, the #{answer[:readout]} turned between " \
          "#{answer[:bracketed_by].join(" and ")} — a threshold in this system, not in a person"
      end
    end
  end
end
