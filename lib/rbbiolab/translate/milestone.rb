# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require_relative "../errors"
require_relative "../translate"

module RbBioLab
  module Translate
    # The milestones between a target and a trial, and what each has to show.
    #
    #   path = RbBioLab::Translate::Milestone.path
    #   path.first.exit_criteria     # what has to be true before the next begins
    #   RbBioLab::Translate::Milestone.next_after(:lead_selection)
    #
    # The order is not a schedule. It is a dependency chain: each milestone
    # needs the evidence the one before it produced, which is why a programme
    # that skips one ends up repeating it. The criteria are deliberately the
    # measurable kind — an editing rate in the target cell type, a measured
    # off-target assay, a potency assay that passes — because a criterion that
    # cannot be measured is a sentence, not a gate.
    module Milestone
      # One milestone.
      Step = Struct.new(:order, :name, :label, :needs, :exit_criteria, :evidence, :note,
                        keyword_init: true) do
        # The evidence keys this milestone's criteria are judged on.
        def evidence_keys = evidence.map { |item| item[:key] }
      end

      # The milestones, in dependency order.
      STEPS = [
        { name: :target_selection, label: "Target selection",
          needs: [],
          exit_criteria: ["the disease mechanism is classified, not assumed",
                          "an editing strategy follows from that mechanism",
                          "the safety gate passes on the design"],
          evidence: [{ key: :mechanism, what: "a classified mechanism with its evidence" },
                     { key: :strategy, what: "a strategy with its rationale" }],
          note: "A programme that starts at the guide rather than the mechanism " \
                "usually rediscovers the mechanism later, at a worse price." },
        { name: :lead_selection, label: "Lead selection",
          needs: [:target_selection],
          exit_criteria: ["editing above the threshold the indication needs, in the " \
                          "target cell type rather than a cell line",
                          "a measured off-target assay, not prediction alone",
                          "the repair outcome spectrum is characterised"],
          evidence: [{ key: :editing_rate, what: "an editing rate with its denominator" },
                     { key: :off_target, what: "a measured off-target assay" },
                     { key: :outcomes, what: "the indel or HDR spectrum" }],
          note: "The threshold belongs to the indication: a few per cent corrects some " \
                "diseases and nothing like enough for others." },
        { name: :proof_of_concept, label: "Proof of concept in a model",
          needs: [:lead_selection],
          exit_criteria: ["the phenotype moves in a model of the disease",
                          "editing is measured in the tissue that matters",
                          "the effect lasts as long as the mechanism predicts"],
          evidence: [{ key: :model, what: "the animal model and what it models" },
                     { key: :phenotype, what: "a phenotypic readout with its statistics" },
                     { key: :durability, what: "how long the effect was followed" }],
          note: "A model that answers the delivery question rarely answers the " \
                "immunology one; which questions this model can answer is part of " \
                "the evidence." },
        { name: :safety_studies, label: "Safety studies",
          needs: [:proof_of_concept],
          exit_criteria: ["toxicology under GLP in a relevant species",
                          "tumorigenicity assessed where the cells persist or the " \
                          "vector integrates",
                          "immunogenicity of the editor and the vector assessed"],
          evidence: [{ key: :toxicology, what: "the GLP toxicology report" },
                     { key: :tumorigenicity, what: "the tumorigenicity assessment" },
                     { key: :immunogenicity, what: "the immunogenicity assessment" }],
          note: "These are the studies a first dose rests on; they are also the ones " \
                "whose absence is hardest to see in a summary." },
        { name: :manufacturing, label: "Manufacturing and release",
          needs: [:lead_selection],
          exit_criteria: ["a defined process at the scale a trial needs",
                          "a potency assay that measures editing",
                          "a batch-release specification with limits"],
          evidence: [{ key: :process, what: "the process description and its scale" },
                     { key: :potency, what: "the potency assay and its limits" },
                     { key: :release, what: "the release specification" }],
          note: "Runs beside the biology rather than after it: a process change late " \
                "in the programme buys a comparability exercise." },
        { name: :regulatory, label: "Regulatory submission",
          needs: %i[safety_studies manufacturing],
          exit_criteria: ["the dossier is complete",
                          "the ethics committee's opinion is favourable",
                          "the competent authority has decided"],
          evidence: [{ key: :dossier, what: "the submitted dossier" },
                     { key: :ethics, what: "the committee's opinion" },
                     { key: :authorisation, what: "the authority's decision" }],
          note: "Two decisions, not one: the committee and the authority answer " \
                "separately, and neither is implied by the other." },
        { name: :first_in_human, label: "First in human",
          needs: [:regulatory],
          exit_criteria: ["a justified starting dose", "stopping rules agreed",
                          "the follow-up commitment in place"],
          evidence: [{ key: :starting_dose, what: "the dose and what justifies it" },
                     { key: :stopping_rules, what: "the stopping rules" },
                     { key: :follow_up, what: "the follow-up plan and its duration" }],
          note: "RbBioLab AI does not calculate the starting dose. The non-clinical " \
                "package and a physician do." }
      ].freeze

      module_function

      # :call-seq:
      #   Milestone.path -> array
      #
      # Every milestone in dependency order.
      def path
        @path ||= STEPS.each_with_index.map do |step, index|
          Step.new(order: index + 1, **step).freeze
        end.freeze
      end

      # :call-seq:
      #   Milestone.find(name) -> step
      #
      # One milestone by name. Raises Error for an unknown one.
      def find(name)
        path.find { |step| step.name == name.to_s.to_sym } or
          raise Error, "unknown milestone #{name.inspect}"
      end

      # :call-seq:
      #   Milestone.next_after(name) -> array
      #
      # The milestones that become possible once this one is done.
      def next_after(name)
        done = find(name).name
        path.select { |step| step.needs.include?(done) }
      end

      # :call-seq:
      #   Milestone.blocked_by(name) -> array
      #
      # What this milestone is waiting on, transitively.
      def blocked_by(name)
        step = find(name)
        step.needs.flat_map { |need| [find(need), *blocked_by(need)] }.uniq
      end
    end
  end
end
