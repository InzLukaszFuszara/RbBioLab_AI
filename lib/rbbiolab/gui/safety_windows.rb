# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require "json"
require_relative "form"
require_relative "result"

module RbBioLab
  module Gui
    # The windows of the Safety and Programme tabs: the safety gate, the GMO
    # classification, consent, data protection, the ethics committee, the
    # submission packet, the development programme, the milestones, the gate
    # on recorded evidence, the animal models, the toxicology studies, the
    # estimate and the dossier.
    #
    # These windows are the ones it would be easiest to make dishonest, so
    # what they refuse to do is written down here and tested:
    #
    # * **A germline design is refused**, and no field in any of these windows
    #   reaches that decision. The refusal is raised by `Safety::Gate` and
    #   shown in the window.
    # * **None of them gives a compliance opinion, a legal opinion, or an
    #   assurance that a package suffices**, and none files anything with
    #   anyone. A missing document is named; it is not written for the user.
    # * **Genetic and patient data stays in the local project store.** The
    #   data-protection window says where the data sits and on what ground,
    #   and offers nowhere to send it.
    # * **Silence is never a pass.** A milestone with no evidence recorded is
    #   `insufficient_evidence`, which outranks a recorded failure.
    # * **No cost that was not quoted**, and no human starting dose in the
    #   dossier.
    module SafetyWindows
      # What each command asks for, and whether it can run without it.
      ASKS = {
        run_gate: { keys: %i[gene context cell_type delivery intent], required: [] },
        show_flags: { keys: %i[gene context cell_type delivery intent], required: [] },
        gmo: { keys: %i[delivery host release], required: [] },
        consent: { keys: %i[consent intent], required: %i[consent] },
        privacy: { keys: %i[project consent], required: [] },
        committee: { keys: %i[study documents gene context cell_type delivery], required: [] },
        packet: { keys: %i[project study documents consent jurisdiction gene context delivery
                           output],
                  required: [] },
        programme: { keys: %i[jurisdiction], required: [] },
        milestones: { keys: %i[milestone], required: [] },
        gate: { keys: %i[milestone evidence_file], required: %i[milestone] },
        animal_models: { keys: %i[models], required: [] },
        safety_studies: { keys: %i[delivery cells expanded local], required: [] },
        estimate: { keys: %i[milestone serial], required: [] },
        dossier: { keys: %i[project gene context delivery cells jurisdiction held output],
                   required: [] }
      }.freeze

      # What the GMO window is and is not answering. An AAV answers
      # "contained use, category 1", which a reader can take for the whole
      # duty; it is one duty of several, and the window says so on every
      # answer rather than on the ones where the domain layer happens to.
      GMO_SCOPE = "This is the GMO question alone. Where the work reaches a person, the " \
                  "clinical-trial regime applies in addition, whichever way this answers."

      # Where this window's own answer differs from what the field declares.
      # The development programme is laid out against the EU instruments,
      # which the Polish ones implement, so that window starts at +eu+ while
      # the packet, the dossier and the regulatory path start at +pl+.
      DEFAULTS = { programme: { jurisdiction: "eu" } }.freeze

      module_function

      # Whether this module runs a command.
      def runs?(id) = ASKS.key?(id.to_sym)

      # What the window says is running while a command runs.
      def label(id) = id.to_s.tr("_", " ").capitalize

      # Everything here is a judgement on records already held.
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

      # :call-seq:
      #   SafetyWindows.run(id, document, values) -> Result
      #
      # Carries out a command with what the form holds. A refusal from the
      # gate is shown as a refusal, in the window.
      def run(id, document, values, _token = nil)
        send("run_#{id}", document, values)
      rescue SafetyRefusal => e
        Result.refusal("Refused: #{label(id)}", e.reasons)
      end

      # The design these windows judge, from the form and what is open.
      def design(document, values)
        { gene: values[:gene] || document[:gene],
          context: values[:context] || document[:context] || values[:cell_type] ||
            document[:cell_type],
          cell_type: values[:cell_type] || document[:cell_type],
          delivery: values[:delivery] || document[:delivery],
          intent: values[:intent] || document[:intent] }.compact
      end

      # The project a window works on.
      def project(document, values)
        return RbBioLab::Project.load(values[:project]) if values[:project]

        document.project || raise(Error, "open a project first: Home ▸ Open project")
      end

      # +safety+: the gate's verdict on the open design. A germline design is
      # refused here as it is everywhere, and no field in this window reaches
      # that decision.
      def run_run_gate(document, values)
        verdict = Safety::Gate.evaluate(design(document, values))
        unless verdict.allowed?
          return Result.refusal("Refused — the gate does not allow this design",
                                verdict.refusals)
        end

        Result.report("Gate: #{verdict.status}",
                      verdict.flags.map { |flag| "Flagged: #{flag}" } +
                      ["Containment: #{verdict.biosafety[:containment]}"],
                      notes: verdict.notes)
      end

      # +flags+: the same verdict, read as the list of what was flagged and
      # why — a flag with no reason beside it is a flag nobody can act on.
      def run_show_flags(document, values)
        verdict = Safety::Gate.evaluate(design(document, values))
        rows = verdict.flags.map { |flag| ["flag", flag] } +
               verdict.refusals.map { |reason| ["refusal", reason] }
        Result.table("#{verdict.status}: #{rows.length} finding(s)", %w[KIND WHY], rows,
                     notes: verdict.notes)
      end

      # +gmo+: whether this work makes a modified organism — and, either way,
      # that the clinical-trial regime still applies, so the answer is never
      # read as a shortcut.
      def run_gmo(_document, values)
        obligation = Safety::Gmo.classify(delivery: values[:delivery] || :rnp,
                                          host: values[:host],
                                          release: values[:release] ? true : false)
        lines = []
        lines << "Containment: #{obligation.containment}" if obligation.containment
        lines << "Authority: #{obligation.authority}" if obligation.authority
        lines += obligation.instruments.map { |item| "Instrument: #{item}" }
        lines += obligation.steps.map { |step| "Step: #{step}" }
        Result.report(obligation.regime.to_s, lines, notes: obligation.notes + [GMO_SCOPE])
      end

      # +consent+: the six elements, checked one by one. The window claims a
      # record is complete only when every element is there.
      def run_consent(_document, values)
        review = Safety::Consent.review(read_json(values[:consent]), protocol: values[:intent])
        rows = Safety::Consent::ELEMENTS.keys.map do |element|
          missing = review.missing.find { |item| item[:element].to_s == element.to_s }
          [element, missing ? "missing" : "present", missing ? missing[:why] : ""]
        end
        title = review.complete? ? "Complete" : "#{review.missing.length} element(s) missing"
        Result.table(title, %w[ELEMENT STATE WHY], rows,
                     notes: review.warnings + review.notes)
      end

      # +privacy+: where the project's genetic data sits, and on what ground.
      # It sits in the local project store, and this window offers nowhere to
      # send it.
      def run_privacy(document, values)
        check = Safety::DataProtection.check(project(document, values),
                                             consent: consent_from(values))
        Result.report("#{check.special_category? ? "Special category" : "Ordinary"} " \
                      "data on the ground of #{check.ground}",
                      check.obligations.map { |item| "Obligation: #{item}" } +
                      check.findings.map { |item| "Finding: #{item}" },
                      notes: check.notes +
                             ["The record stays in the local project store. Nothing in this " \
                              "window sends it anywhere."])
      end

      # +committee+: which committee decides, and what it is owed. A missing
      # document is named, never written.
      def run_committee(document, values)
        study = values[:study] || Safety::Ethics.study_for(design(document, values))
        submission = Safety::Ethics.review(study, provided: values[:documents] || [])
        rows = submission.documents.map do |doc|
          missing = submission.missing.any? { |item| item[:name] == doc[:name] }
          [doc[:name], missing ? "missing" : "provided", doc[:purpose]]
        end
        Result.table("#{submission.committee} (#{submission.study})",
                     ["DOCUMENT", "STATE", "WHAT IT IS FOR"], rows,
                     notes: ["Basis: #{submission.basis}"] + submission.notes)
      end

      # +packet+: the submission packet, written out. RbBioLab AI does not
      # write what is missing, and files nothing with anyone.
      def run_packet(document, values)
        built = project(document, values)
        packet = Safety::Packet.assemble(built, design: design(document, values),
                                                consent: consent_from(values),
                                                study: values[:study]&.to_sym,
                                                provided: values[:documents] || [],
                                                jurisdiction: values[:jurisdiction] || :pl)
        paths = Safety::Packet.write(packet, values[:output] || "submission")
        Result.report("#{packet.study} — #{packet.committee}",
                      packet.missing.map { |doc| "Missing: #{doc[:name]} — #{doc[:purpose]}" },
                      notes: paths.map { |path| "Wrote #{path}" } +
                             ["A missing document is not filled in by RbBioLab AI; the " \
                              "investigator writes it. Nothing has been filed with anyone."])
      end

      # +programme+: what a development programme has to produce, stage by
      # stage.
      def run_programme(_document, values)
        plan = Safety::Programme.plan((values[:jurisdiction] || :eu).to_sym)
        rows = plan.stages.map do |stage|
          [stage.order, stage.label, stage.outputs.join("; "), stage.standard]
        end
        Result.table("#{plan.label} — entry at #{plan.entry}",
                     %w[STAGE WHAT OUTPUTS STANDARD], rows,
                     notes: plan.expedited.map { |item| "Expedited: #{item}" } + plan.notes)
      end

      # +milestones+: the path from a target to a trial, with what each step
      # needs and what lets it be called done.
      def run_milestones(_document, values)
        steps = if values[:milestone]
                  [Translate::Milestone.find(values[:milestone])]
                else
                  Translate::Milestone.path
                end
        lines = steps.flat_map do |step|
          ["#{step.order}. #{step.label}"] +
            step.needs.map { |need| "   needs: #{need}" } +
            step.exit_criteria.map { |item| "   done when: #{item}" } +
            ["   #{step.note}"]
        end
        Result.report("#{steps.length} milestone(s)", lines,
                      notes: ["RbBioLab AI does not calculate a human starting dose at the " \
                              "last milestone; that is the sponsor's and the regulator's."])
      end

      # +gate+: the verdict on one milestone, judged on the evidence that is
      # recorded. Missing evidence is insufficient_evidence, which outranks a
      # recorded failure: silence is never a pass.
      def run_gate(_document, values)
        evidence = values[:evidence_file] ? read_json(values[:evidence_file]) : {}
        verdict = Translate::Decision.judge(values[:milestone], evidence: evidence)
        rows = verdict.findings.map { |item| [item.state, item.key, item.reason] }
        Result.table("#{verdict.milestone}: #{verdict.outcome}", %w[STATE EVIDENCE WHY], rows,
                     notes: [verdict.meaning, verdict.note])
      end

      # +models+: the animal models, and what each one cannot answer — the
      # second column is the one that matters.
      def run_animal_models(_document, values)
        names = Array(values[:models])
        models = if names.empty?
                   Translate::AnimalModel::MODELS.keys.map { |n| Translate::AnimalModel.find(n) }
                 else
                   names.map { |name| Translate::AnimalModel.find(name) }
                 end
        rows = models.map do |model|
          [model.label, model.species, model.models_what, model.cannot_answer.join("; ")]
        end
        notes = models.map { |model| "#{model.label}: #{model.reference}" }
        notes += names.empty? ? [] : gap_notes(names)
        Result.table("#{models.length} model(s)",
                     ["MODEL", "SPECIES", "MODELS", "CANNOT ANSWER"], rows, notes: notes)
      end

      # What no model in the chosen set answers.
      def gap_notes(names)
        Translate::AnimalModel.gaps(Array(names)).map do |gap|
          "Gap: #{gap} — no model in this set answers it"
        end
      end

      # +studies+: the safety studies this product needs, each with the
      # question it answers.
      def run_safety_studies(_document, values)
        plan = Translate::Toxicology.plan(delivery: values[:delivery] || :rnp,
                                          cells: values[:cells],
                                          expanded: values[:expanded] ? true : false,
                                          systemic: !values[:local])
        rows = plan.studies.map do |study|
          [study.label, study.question, study.standard, study.when_needed]
        end
        Result.table("#{plan.studies.length} study(ies)",
                     %w[STUDY QUESTION STANDARD WHEN], rows,
                     notes: plan.warnings + plan.notes)
      end

      # +estimate+: how long the programme takes, in ranges, with the
      # statutory clocks cited. No cost appears that was not quoted.
      def run_estimate(_document, values)
        span = Translate::Estimate.duration(values[:milestone] && [values[:milestone]],
                                            parallel: !values[:serial])
        lines = ["#{span.months.first} to #{span.months.last} months in parallel",
                 "#{span.serial_months.first} to #{span.serial_months.last} months in series"]
        lines += span.clocks.map { |name, clock| "#{name}: #{clock[:days]} days — #{clock[:basis]}" }
        Result.report("#{span.months.first}–#{span.months.last} months", lines,
                      notes: span.basis +
                             ["No cost is shown that RbBioLab AI was not quoted."])
      end

      # +dossier+: the five CTD modules, with what only the sponsor can write
      # left outstanding. Module 5 states that no human starting dose is
      # calculated.
      def run_dossier(document, values)
        built = project(document, values)
        dossier = Translate::Dossier.assemble(built, design: design(document, values),
                                                     jurisdiction: values[:jurisdiction] || :pl,
                                                     delivery: values[:delivery],
                                                     cells: values[:cells],
                                                     held: values[:held] || [])
        paths = Translate::Dossier.write(dossier, values[:output] || "dossier")
        rows = dossier.modules.map do |mod|
          [mod.number, mod.title, mod.outstanding.length]
        end
        Result.table("#{dossier.modules.length} module(s)", %w[MODULE TITLE OUTSTANDING], rows,
                     notes: paths.map { |path| "Wrote #{path}" } + [dossier.statement])
      end

      # The consent record a window was given, where it was given one.
      def consent_from(values)
        values[:consent] && read_json(values[:consent])
      end

      # A JSON file with its keys as symbols.
      def read_json(path) = JSON.parse(File.read(path), symbolize_names: true)
    end
  end
end
