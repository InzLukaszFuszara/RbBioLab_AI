# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require_relative "../gui"
require_relative "../errors"
require_relative "../design/strategy"

module RbBioLab
  module Gui
    # The design wizard, reached from the ribbon's Home tab.
    #
    # The wizard walks the workflow in the order the decisions actually have to
    # be made: the target first, then the disease mechanism, then the editing
    # strategy, and only then a guide RNA. It exists because the expensive
    # mistake in this field is not a badly scored guide, it is a well-scored
    # guide aimed at the wrong mechanism, and a wizard that asks about the
    # mechanism before it offers a spacer makes that mistake harder to make.
    #
    # The steps are declared here as data, like the ribbon, so the same
    # definition drives the GTK4 panel, the rationale shown beside it and the
    # visual scenario that photographs it. Steps belonging to a later version
    # are listed and shown disabled, never hidden.
    #
    #   RbBioLab::Gui::Wizard.step_ids      # => [:target, :mechanism, :strategy, ...]
    #   RbBioLab::Gui::Wizard.available     # => [{ id: :target, ... }, ...]
    #
    module Wizard
      # Widget id of the wizard panel, which the visual scenarios name.
      WIDGET_ID = "rbbiolab-wizard"

      # The wizard's steps. +fields+ are what the step asks for; +available+ is
      # false for a step a later version implements.
      STEPS = [
        {
          id: :target, number: 1, label: "Target",
          prompt: "Which gene, in which cells, and are they edited outside or inside the body?",
          fields: %i[gene cell_type cell_autonomous], available: true
        },
        {
          id: :mechanism, number: 2, label: "Mechanism",
          prompt: "What does the variant do: lose function, gain function, or poison the normal product?",
          fields: %i[consequence inheritance zygosity evidence last_exon], available: true
        },
        {
          id: :strategy, number: 3, label: "Strategy",
          prompt: "Which kind of edit treats that mechanism in these cells?",
          fields: %i[strategy], available: true
        },
        {
          id: :editor, number: 4, label: "Editor",
          prompt: "Which nuclease or editor carries the strategy out?",
          fields: %i[nuclease modality editor], available: true
        },
        {
          id: :guide, number: 5, label: "Guide",
          prompt: "Which guide RNA, scored on-target and off-target?",
          fields: %i[guide], available: false
        },
        {
          id: :delivery, number: 6, label: "Delivery",
          prompt: "How does the editor reach the cells?",
          fields: %i[vector dose], available: false
        }
      ].freeze

      module_function

      # Ids of the steps, in order.
      def step_ids = STEPS.map { |step| step[:id] }

      # :call-seq:
      #   Wizard.step(id) -> hash
      #
      # One step's definition. Raises UnknownComponentError for an unknown step.
      def step(id)
        STEPS.find { |candidate| candidate[:id] == id.to_sym } or
          raise UnknownComponentError, "unknown wizard step #{id.inspect}"
      end

      # The steps this version can actually run.
      def available = STEPS.select { |step| step[:available] }

      # :call-seq:
      #   Wizard.rationale(plan) -> array of string
      #
      # The rationale panel's lines for a Design::Strategy::Plan: what was
      # concluded, what follows from it, and what is still open. This is the
      # text the wizard shows beside its recommendation, and the visual
      # scenario checks it word for word.
      def rationale(plan)
        lines = ["Mechanism: #{plan.mechanism.mechanism.to_s.tr("_", " ")} " \
                 "(#{plan.mechanism.confidence} confidence)"]
        lines += plan.mechanism.rationale
        lines << "Target: #{plan.target.label} — #{plan.target.mode.to_s.tr("_", " ")}, " \
                 "#{plan.target.cell_cycle.to_s.tr("_", " ")}"
        lines << "Somatic sufficiency: #{plan.somatic[:rationale]}"
        lines << "Recommended: #{plan.recommended.label} (score #{plan.recommended.score})"
        lines += plan.recommended.rationale
        lines += plan.recommended.cautions.map { |caution| "Caution: #{caution}" }
        lines += plan.mechanism.next_steps.map { |next_step| "Next: #{next_step}" }
        lines
      end

      # :call-seq:
      #   Wizard.strategy_rows(plan) -> array of array
      #
      # The ranked strategies as table rows: label, score, modalities, the
      # version that designs them, and the first caution if there is one.
      def strategy_rows(plan)
        plan.strategies.map do |candidate|
          [candidate.label, candidate.score,
           candidate.modalities.map do |modality|
             Design::Strategy::MODALITY_LABELS.fetch(modality, modality.to_s.tr("_", " "))
           end.join(", "),
           candidate.available, candidate.cautions.first || "—"]
        end
      end
    end
  end
end
