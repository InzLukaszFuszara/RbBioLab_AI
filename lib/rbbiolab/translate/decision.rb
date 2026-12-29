# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require_relative "../errors"
require_relative "../translate"
require_relative "milestone"

module RbBioLab
  module Translate
    # The go / no-go decision at a gate, judged on recorded evidence.
    #
    #   verdict = RbBioLab::Translate::Decision.judge(:lead_selection,
    #                                                evidence: { editing_rate: ... })
    #   verdict.outcome   # :go, :no_go or :insufficient_evidence
    #   verdict.missing   # what the gate asked for and did not get
    #
    # The outcome has three values, not two, and the third one matters most.
    # A gate with evidence missing is not a no — it is a gate that cannot be
    # judged, and saying so is the only honest answer. Programmes get into
    # trouble by reading silence as a pass, so RbBioLab AI never returns a go
    # while a required piece of evidence is absent.
    #
    # A recorded result that fails its criterion is a no-go, and the verdict
    # says which criterion and on what reading. Nothing here is binding: a
    # programme may go on past a no-go, and the record will say that it did.
    module Decision
      # The outcomes, and what each means.
      OUTCOMES = {
        go: "the evidence the gate asked for is on record and meets its criteria",
        no_go: "a recorded result fails a criterion of this gate",
        insufficient_evidence: "the gate cannot be judged: evidence it asked for is missing"
      }.freeze

      # One finding about one piece of evidence.
      Finding = Struct.new(:key, :what, :state, :value, :reason, keyword_init: true)

      # The verdict at a gate.
      Verdict = Struct.new(:milestone, :outcome, :findings, :missing, :failures, :note,
                           keyword_init: true) do
        # True only for an outright go.
        def go? = outcome == :go

        # What the outcome means, in the gate's own words.
        def meaning = OUTCOMES[outcome]
      end

      # Said with every verdict.
      NOTE = "A gate is a record of a decision, not a permission: the programme owner " \
             "decides, and this says what the evidence supported when they did."

      module_function

      # :call-seq:
      #   Decision.judge(milestone, evidence: {}) -> verdict
      #
      # Judge a gate on what is recorded. Each evidence value may be +true+,
      # a result hash carrying <tt>:pass</tt>, or anything else, which counts as
      # recorded without a verdict of its own.
      def judge(milestone, evidence: {})
        step = Milestone.find(milestone)
        findings = step.evidence.map { |item| finding_for(item, evidence) }
        missing = findings.select { |item| item.state == :missing }
        failures = findings.select { |item| item.state == :failed }
        Verdict.new(milestone: step.name, outcome: outcome_for(missing, failures),
                    findings: findings, missing: missing, failures: failures,
                    note: NOTE).freeze
      end

      # :call-seq:
      #   Decision.criteria(milestone) -> array
      #
      # What this gate asks for, in the words a reviewer will read.
      def criteria(milestone)
        step = Milestone.find(milestone)
        step.exit_criteria.zip(step.evidence.map { |item| item[:what] })
            .map { |criterion, evidence| { criterion: criterion, evidence: evidence } }
      end

      # :call-seq:
      #   Decision.route(verdicts) -> hash
      #
      # Where a programme stands across several gates: what it may begin, what
      # it is waiting on, and what it decided against.
      def route(verdicts)
        passed = verdicts.select(&:go?).map(&:milestone)
        { passed: passed,
          open: passed.flat_map { |name| Milestone.next_after(name).map(&:name) } - passed,
          waiting: verdicts.select { |v| v.outcome == :insufficient_evidence }.map(&:milestone),
          stopped: verdicts.select { |v| v.outcome == :no_go }.map(&:milestone) }
      end

      # The state of one requested piece of evidence.
      def finding_for(item, evidence)
        key = item[:key]
        value = evidence[key] || evidence[key.to_s]
        state, reason = state_of(value)
        Finding.new(key: key, what: item[:what], state: state, value: value,
                    reason: reason).freeze
      end

      # How a recorded value reads: missing, failed, or recorded.
      def state_of(value)
        case value
        when nil, false then [:missing, "nothing is on record"]
        when Hash
          pass = value[:pass].nil? ? value["pass"] : value[:pass]
          next_state_for(pass, value)
        else [:recorded, "recorded, with no pass or fail of its own"]
        end
      end

      # A hash's own verdict, where it carries one.
      def next_state_for(pass, value)
        note = value[:note] || value["note"]
        case pass
        when nil then [:recorded, note || "recorded, with no pass or fail of its own"]
        when false then [:failed, note || "the recorded result fails this criterion"]
        else [:passed, note || "the recorded result meets this criterion"]
        end
      end

      # Missing evidence outranks a failure: a gate that cannot be judged is
      # not a gate that was judged and failed.
      def outcome_for(missing, failures)
        return :insufficient_evidence if missing.any?
        return :no_go if failures.any?

        :go
      end
    end
  end
end
