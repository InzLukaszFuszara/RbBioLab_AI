# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require_relative "ribbon"
require_relative "wizard"

module RbBioLab
  module Gui
    # The names the window gives its widgets.
    #
    # They live here rather than in MainWindow because the visual harness, the
    # panels and the Cucumber steps all look a widget up by name, and a list
    # that three readers share is not part of the window's own behaviour.
    module WidgetIds
      # Every widget name, by the area of the window it belongs to.
      ALL = {
        ribbon: Ribbon::WIDGET_ID,
        banner: "rbbiolab-research-use-banner",
        status: "rbbiolab-status-line",
        search: "rbbiolab-command-search",
        report: "rbbiolab-report-panel",
        form: "rbbiolab-command-form",
        result: "rbbiolab-command-result",
        open_files: "rbbiolab-open-files",
        cancel: "rbbiolab-cancel-command",
        dashboard: "rbbiolab-project-dashboard",
        sequence_view: "rbbiolab-sequence-view",
        guide_table: "rbbiolab-guide-table",
        offtarget_view: "rbbiolab-offtarget-view",
        safety_refusal: "rbbiolab-germline-block",
        wizard: Wizard::WIDGET_ID,
        wizard_prompt: "rbbiolab-wizard-prompt",
        wizard_strategies: "rbbiolab-wizard-strategies",
        wizard_rationale: "rbbiolab-wizard-rationale",
        plasmid: "rbbiolab-plasmid-map",
        plasmid_features: "rbbiolab-plasmid-features",
        plasmid_digest: "rbbiolab-plasmid-digest",
        delivery: "rbbiolab-delivery-plan",
        delivery_payload: "rbbiolab-delivery-payload",
        delivery_vector: "rbbiolab-delivery-vector",
        delivery_warnings: "rbbiolab-delivery-warnings",
        amplicon: "rbbiolab-amplicon-report",
        amplicon_alleles: "rbbiolab-amplicon-alleles",
        amplicon_spectrum: "rbbiolab-amplicon-spectrum",
        amplicon_warnings: "rbbiolab-amplicon-warnings",
        notebook: "rbbiolab-notebook-record",
        notebook_sections: "rbbiolab-notebook-sections",
        notebook_gaps: "rbbiolab-notebook-gaps",
        compliance: "rbbiolab-compliance-packet",
        compliance_verdict: "rbbiolab-compliance-verdict",
        compliance_sections: "rbbiolab-compliance-sections",
        compliance_missing: "rbbiolab-compliance-missing",
        programme: "rbbiolab-programme-path",
        programme_gates: "rbbiolab-programme-gates",
        programme_models: "rbbiolab-programme-models",
        programme_span: "rbbiolab-programme-span",
        programme_outstanding: "rbbiolab-programme-outstanding",
        fold: "rbbiolab-rna-fold",
        fold_structure: "rbbiolab-rna-fold-structure",
        fold_parameters: "rbbiolab-rna-fold-parameters",
        fold_secondary: "rbbiolab-secondary-structure",
        sources: "rbbiolab-reference-sources",
        sources_list: "rbbiolab-reference-sources-list",
        sources_restricted: "rbbiolab-reference-sources-restricted"
      }.freeze
    end
  end
end
