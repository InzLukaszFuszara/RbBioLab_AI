# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require_relative "../errors"

module RbBioLab
  module Gui
    # The ribbon's icons, apart from the layout so that neither is hard to
    # read for the other's sake.
    module RibbonIcons
      # The icon of each command, as one Unicode character.
      #
      # They are deliberately **monochrome symbols rather than emoji**: an
      # emoji is drawn by a colour font the desktop may not have, and where it
      # is missing the button shows a tofu box instead of its icon. Every
      # glyph here was rendered in a real GTK4 button and looked at before it
      # was chosen. An icon never stands alone — the label is beside it — so a
      # glyph that reads as a hint is enough, and no icon has to carry a
      # meaning on its own.
      #
      # An icon is repeated only where two commands do the same thing in
      # different places: Nuclease and Digest both cut (✂), and the Notebook's
      # audit trail and the Safety tab's are the same trail (⚭). Everywhere
      # else a repeat was a sign that one of the two was badly chosen, and a
      # spec keeps it that way.
      ALL = {
        new_project: "✶", open_project: "▤", save_project: "⤓",
        open_fasta: "≡", open_genbank: "≣",
        target_context: "◎", mechanism: "⚛", strategy: "⌖", wizard: "➜",
        choose_assembly: "⬓", load_gff3: "⌸", load_vcf: "⚕",
        cache_status: "⛁", offline_mode: "⊘",
        preferences: "⚙", capabilities: "ℹ", about: "☗",
        choose_nuclease: "✂", find_guides: "⌕", scan_offtargets: "⚠",
        apply_variants: "⊻", repair_outcomes: "⟲",
        base_editor: "✎", prime_editor: "✐", modulator: "⇅", integrase: "⤢",
        donor: "⊕", plasmid: "◯", digest: "✂", assemble: "⧉", primers: "⇄",
        cassette: "▦", optimise: "⊜", synthesis: "⚒", export: "⤒",
        payload: "◉", aav: "⬡", lnp: "◌", gold: "✹", integrating: "⊗",
        electroporation: "↯", animal_dose: "℞", biodistribution: "⁂",
        tide: "∿", cleavage: "▥", amplicon: "⋮", measured: "⌁",
        structural: "⤬", p53: "☡", readout: "⇗",
        fetch_structure: "⇓", complex: "⬢", viewer: "⊙",
        hybridisation: "⇌", folding: "↺", mfe: "⌒", ensemble: "⟡", opening: "⟜",
        modified: "⥁", secondary: "⌇",
        dynamics: "⏱", kinetics: "∫",
        add_construct: "＋", add_experiment: "⊞", register: "☑",
        protocol: "☰", inventory: "▩", passages: "⇶",
        pipeline: "⚯", trail: "⚭", export_report: "⎙",
        run_gate: "⛊", show_flags: "⚑", audit_trail: "⚭",
        regulatory_path: "⚖", programme: "⌗",
        gmo: "⌬", consent: "✔", privacy: "⧈", committee: "☍", packet: "⊡",
        milestones: "⚐", gate: "⎋", animal_models: "⚲", safety_studies: "⚗",
        estimate: "⧖", dossier: "❏",
        biosamples: "◍", chromatin: "▧", accessibility: "◫", methylation: "⊛",
        cpg_islands: "▨", architecture: "⟐", elements: "⚟", repeats: "⁑",
        clock: "⧗",
        effectors: "⬣", start_sites: "⇥", repress: "⊖", activate: "⍐",
        writers: "✑", mark: "❂", boundary: "⊣", binding: "⌅",
        proteome: "⛃", protein: "⌾", abundance: "▰", partners: "⧅",
        domains: "▣", fusion: "⫘", split: "⋔", switches: "⏻", solubility: "◰", coding: "⬔",
        transcript: "⍉", truncation: "⌻", bystanders: "⍟", regulation: "◱",
        silencing: "◲", alleles: "⬕",
        epitopes: "▢", neoantigens: "⍤", deimmunise: "⍥", immunity: "⎔", ligandome: "⏢",
        assays: "⍚", phasing: "⍜", peptides: "⌺", mosaic: "⊠",
        tools: "❖", database: "◩", methylome: "⌹", spectra: "⍡", provenance: "◪",
        attributes: "✦", impurities: "⌵", stability: "⌷", biomarkers: "⌽", durability: "⌘",
        chain: "⛓", disagree: "⚡", allelic: "◖", verify: "◗", threshold: "⌼",
        browse: "▭", heatmap: "⬚", contacts: "⬛", residues: "⬤", linear: "▬",
        ions: "⟓",
        crop_genomes: "⊺", homoeologs: "⋈", excise: "⧓", binding_elements: "⌶",
        herds: "⟠", variation: "⫯", founder: "⩘", carriers: "⨇",
        splice: "⟗", cryptic: "⟚", skipping: "⟖"
      }.freeze

      module_function

      # :call-seq:
      #   RibbonIcons.for(command_id) -> string
      #
      # The icon of a command. Raises for a command with none, because a
      # button drawn without its icon is a gap a reader notices and a test
      # does not.
      def for(command_id)
        ALL.fetch(command_id.to_sym) do
          raise UnknownComponentError, "no icon for #{command_id.inspect}"
        end
      end
    end
  end
end
