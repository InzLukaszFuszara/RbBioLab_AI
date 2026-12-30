# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require_relative "design_windows"
require_relative "construct_windows"
require_relative "delivery_windows"
require_relative "validation_windows"
require_relative "model_windows"
require_relative "notebook_windows"
require_relative "safety_windows"
require_relative "system_windows"
require_relative "epigenome_windows"
require_relative "epigenome_edit_windows"
require_relative "mark_windows"
require_relative "proteome_windows"
require_relative "engineering_windows"
require_relative "consequence_windows"
require_relative "immunity_windows"
require_relative "multiomic_windows"
require_relative "analysis_windows"
require_relative "product_windows"
require_relative "integration_windows"
require_relative "browser_windows"
require_relative "crop_windows"
require_relative "livestock_windows"
require_relative "splicing_windows"

module RbBioLab
  module Gui
    # Which module holds a command's window.
    #
    # The windows are grouped by the tab they sit under, and each group is
    # built the same way: a list of parameter keys and a runner. Whoever opens
    # a window asks here rather than naming a group, so a window can move
    # between groups without the caller knowing.
    module Windows
      # The groups, in the order they are asked.
      GROUPS = [DesignWindows, ConstructWindows, DeliveryWindows, ValidationWindows,
                ModelWindows, NotebookWindows, SafetyWindows,
                SystemWindows, EpigenomeWindows, EpigenomeEditWindows,
                MarkWindows, ProteomeWindows, EngineeringWindows,
                ConsequenceWindows, ImmunityWindows, MultiomicWindows,
                AnalysisWindows, ProductWindows, IntegrationWindows,
                BrowserWindows, CropWindows,
                LivestockWindows, SplicingWindows].freeze

      # Which command of the command line each window carries out. This is the
      # parity contract of v2.0.0: every command in +CLI::COMMANDS+ appears
      # here exactly once, apart from +gui+, which is how the window starts,
      # and +help+, which is the command line's own summary. A command added
      # to the CLI without a window fails a spec, the way a ribbon command
      # that answered nothing used to.
      COVERS = {
        strategy: %w[strategy], find_guides: %w[guides], base_editor: %w[editors],
        prime_editor: %w[pegrna], modulator: %w[modulate], integrase: %w[insert],
        repair_outcomes: %w[outcomes], scan_offtargets: %w[offtargets],
        donor: %w[donor], plasmid: %w[plasmid], digest: %w[digest], optimise: %w[optimise],
        primers: %w[primers], assemble: %w[assemble], cassette: %w[cassette],
        synthesis: %w[synthesis], export: %w[export],
        payload: %w[payload], aav: %w[aav], lnp: %w[lnp], gold: %w[gold],
        integrating: %w[vector], electroporation: %w[electroporation],
        animal_dose: %w[animal], biodistribution: %w[biodistribution],
        regulatory_path: %w[legal],
        amplicon: %w[amplicon], tide: %w[tide], cleavage: %w[cleavage],
        measured: %w[measured], structural: %w[structural], p53: %w[p53], readout: %w[readout],
        fetch_structure: %w[structure], complex: %w[complex], hybridisation: %w[duplex],
        folding: %w[folding], mfe: %w[mfe], ensemble: %w[ensemble],
        opening: %w[opening], secondary: %w[secondary], dynamics: %w[dynamics],
        kinetics: %w[kinetics], viewer: %w[view], modified: %w[modified],
        protocol: %w[protocol], inventory: %w[inventory], passages: %w[passages],
        register: %w[register], pipeline: %w[pipeline], trail: %w[trail],
        export_report: %w[report],
        run_gate: %w[safety], gmo: %w[gmo], consent: %w[consent], privacy: %w[privacy],
        committee: %w[committee], programme: %w[programme], packet: %w[packet],
        milestones: %w[milestones], gate: %w[gate], animal_models: %w[models],
        safety_studies: %w[studies], estimate: %w[estimate], dossier: %w[dossier],
        cache_status: %w[cache], capabilities: %w[capabilities], about: %w[version],
        biosamples: %w[biosamples], chromatin: %w[chromatin], accessibility: %w[access],
        methylation: %w[methylation], cpg_islands: %w[cpg], architecture: %w[architecture],
        elements: %w[elements], repeats: %w[repeats], clock: %w[clock],
        effectors: %w[effectors], start_sites: %w[tss], repress: %w[repress],
        activate: %w[activate], writers: %w[writers], mark: %w[mark],
        boundary: %w[boundary], binding: %w[binding],
        proteome: %w[proteome], protein: %w[protein], abundance: %w[abundance],
        partners: %w[partners], domains: %w[domains], fusion: %w[fusion],
        split: %w[split], switches: %w[switches], solubility: %w[solubility],
        coding: %w[coding], transcript: %w[transcript], truncation: %w[truncation],
        bystanders: %w[bystanders], regulation: %w[regulation], silencing: %w[silencing],
        alleles: %w[alleles], epitopes: %w[epitopes], neoantigens: %w[neoantigens],
        deimmunise: %w[deimmunise], immunity: %w[immunity], ligandome: %w[ligandome],
        assays: %w[assays], phasing: %w[phasing], peptides: %w[peptides],
        mosaic: %w[mosaic], tools: %w[tools], database: %w[database],
        methylome: %w[methylome], spectra: %w[spectra], provenance: %w[provenance],
        attributes: %w[attributes], impurities: %w[impurities], stability: %w[stability],
        biomarkers: %w[biomarkers], durability: %w[durability],
        chain: %w[chain], disagree: %w[disagree], allelic: %w[allelic],
        verify: %w[verify], threshold: %w[threshold],
        browse: %w[browse], heatmap: %w[heatmap], contacts: %w[contacts],
        residues: %w[residues], linear: %w[linear], ions: %w[ions],
        herds: %w[herds], variation: %w[variation], founder: %w[founder],
        carriers: %w[carriers],
        crop_genomes: %w[genomes], homoeologs: %w[homoeologs],
        excise: %w[excise], binding_elements: %w[ebe],
        splice: %w[splice], cryptic: %w[cryptic], skipping: %w[skipping]
      }.freeze

      # The commands of the command line that are the front end itself rather
      # than work a window could do.
      FRONT_END_ONLY = %w[gui help].freeze

      module_function

      # :call-seq:
      #   Windows.for(id) -> module
      #
      # The group that runs a command, or nil when no window does yet.
      def for(id) = GROUPS.find { |group| group.runs?(id) }

      # Whether any window runs a command.
      def runs?(id) = !self.for(id).nil?
    end
  end
end
