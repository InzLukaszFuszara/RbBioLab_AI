# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

module RbBioLab
  module Gui
    # The ribbon's layout, as data.
    #
    # It lives in a file of its own because it is the longest declaration in the
    # application and it grows with every version: v2.1.0 added the Epigenome
    # tab and pushed Ribbon past the module-length limit, which is the same
    # reason the icons moved out in v2.0.1. Ribbon holds the behaviour and this
    # file holds the layout; the two are one module to every caller.
    module Ribbon
      # The ribbon layout: tabs, each with groups of commands. +action+ is the
      # GTK action name; a command with +enabled: false+ names a step that a
      # later version implements, and the button is shown disabled rather than
      # hidden, so the shape of the workflow stays visible.
      TABS = [
        {
          id: :home, label: "Home",
          groups: [
            { label: "Project",
              commands: [
                { id: :new_project, label: "New", action: "app.project-new" },
                { id: :open_project, label: "Open", action: "app.project-open" },
                { id: :save_project, label: "Save", action: "app.project-save" }
              ] },
            { label: "Sequence",
              commands: [
                { id: :open_fasta, label: "Open FASTA", action: "app.sequence-open-fasta" },
                { id: :open_genbank, label: "Open GenBank", action: "app.sequence-open-genbank" }
              ] },
            { label: "Target",
              commands: [
                { id: :target_context, label: "Target cells", action: "app.target-context" },
                { id: :mechanism, label: "Mechanism", action: "app.target-mechanism" },
                { id: :strategy, label: "Strategy", action: "app.target-strategy" }
              ] },
            { label: "Workflow",
              commands: [{ id: :wizard, label: "Wizard", action: "app.wizard" }] }
          ]
        },
        {
          id: :data, label: "Reference data",
          groups: [
            { label: "Assembly",
              commands: [
                { id: :choose_assembly, label: "Assembly", action: "app.data-assembly" },
                { id: :load_gff3, label: "Load GFF3", action: "app.data-load-gff3" }
              ] },
            { label: "Patient",
              commands: [{ id: :load_vcf, label: "Load VCF", action: "app.data-load-vcf" }] },
            { label: "Cache",
              commands: [
                { id: :cache_status, label: "Cache", action: "app.data-cache" },
                { id: :offline_mode, label: "Offline", action: "app.data-offline" }
              ] },
            { label: "Application",
              commands: [
                { id: :preferences, label: "Preferences", action: "app.data-preferences" },
                { id: :capabilities, label: "Capabilities", action: "app.data-capabilities" },
                { id: :about, label: "About", action: "app.data-about" }
              ] }
          ]
        },
        {
          id: :design, label: "Design",
          groups: [
            { label: "Nuclease",
              commands: [
                { id: :choose_nuclease, label: "Nuclease", action: "app.design-nuclease" },
                { id: :find_guides, label: "Find guides", action: "app.design-find-guides" }
              ] },
            { label: "Assessment",
              commands: [
                { id: :scan_offtargets, label: "Off-targets", action: "app.design-offtargets" },
                { id: :apply_variants, label: "Apply variants", action: "app.design-apply-variants" },
                { id: :repair_outcomes, label: "Repair outcomes", action: "app.design-outcomes" }
              ] },
            { label: "Editors",
              commands: [
                { id: :base_editor, label: "Base editor", action: "app.design-base-editor" },
                { id: :prime_editor, label: "Prime editing", action: "app.design-prime" },
                { id: :modulator, label: "CRISPRa / CRISPRi", action: "app.design-modulate" },
                { id: :integrase, label: "Large insertion", action: "app.design-insert" }
              ] },
            { label: "Crops",
              commands: [
                { id: :crop_genomes, label: "Crop genomes", action: "app.crop-genomes" },
                { id: :homoeologs, label: "Homoeologs", action: "app.crop-homoeologs" },
                { id: :excise, label: "Paired deletion", action: "app.crop-excise" },
                { id: :binding_elements, label: "Promoter elements", action: "app.crop-elements" }
              ] },
            { label: "Livestock",
              commands: [
                { id: :herds, label: "Farm genomes", action: "app.livestock-herds" },
                { id: :variation, label: "Breed variants", action: "app.livestock-variation" },
                { id: :founder, label: "Founder plan", action: "app.livestock-founder" },
                { id: :carriers, label: "Carrier surveys", action: "app.livestock-carriers" }
              ] },
            { label: "Splicing",
              commands: [
                { id: :splice, label: "Splice sites", action: "app.splicing-splice" },
                { id: :cryptic, label: "Sites an allele moves", action: "app.splicing-cryptic" },
                { id: :skipping, label: "Reading frame", action: "app.splicing-skipping" }
              ] }
          ]
        },
        {
          id: :epigenome, label: "Epigenome",
          groups: [
            { label: "Cells",
              commands: [
                { id: :biosamples, label: "Biosamples", action: "app.epigenome-biosamples" }
              ] },
            { label: "Chromatin",
              commands: [
                { id: :chromatin, label: "Chromatin state", action: "app.epigenome-chromatin" },
                { id: :accessibility, label: "Accessibility", action: "app.epigenome-access" }
              ] },
            { label: "Methylation",
              commands: [
                { id: :methylation, label: "Methylation", action: "app.epigenome-methylation" },
                { id: :cpg_islands, label: "CpG islands", action: "app.epigenome-cpg" },
                { id: :clock, label: "Methylation clock", action: "app.epigenome-clock" }
              ] },
            { label: "Architecture",
              commands: [
                { id: :architecture, label: "Domains and CTCF",
                  action: "app.epigenome-architecture" },
                { id: :elements, label: "Regulatory elements",
                  action: "app.epigenome-elements" },
                { id: :repeats, label: "Repeats", action: "app.epigenome-repeats" }
              ] },
            { label: "Editing",
              commands: [
                { id: :effectors, label: "Effectors", action: "app.epigenome-effectors" },
                { id: :start_sites, label: "Start sites", action: "app.epigenome-tss" },
                { id: :repress, label: "Repress a gene", action: "app.epigenome-repress" },
                { id: :activate, label: "Activate a gene", action: "app.epigenome-activate" }
              ] },
            { label: "Marks",
              commands: [
                { id: :writers, label: "Writers and erasers", action: "app.epigenome-writers" },
                { id: :mark, label: "Write or erase a mark", action: "app.epigenome-mark" },
                { id: :boundary, label: "Domain boundary", action: "app.epigenome-boundary" },
                { id: :binding, label: "Binding sites", action: "app.epigenome-binding" }
              ] },
            { label: "Proteome",
              commands: [
                { id: :proteome, label: "Proteome sources", action: "app.proteome-sources" },
                { id: :protein, label: "Protein features", action: "app.proteome-protein" },
                { id: :abundance, label: "Protein abundance", action: "app.proteome-abundance" },
                { id: :partners, label: "Interaction partners", action: "app.proteome-partners" }
              ] },
            { label: "Effector",
              commands: [
                { id: :domains, label: "Editor domains", action: "app.effector-domains" },
                { id: :fusion, label: "Fusion layout", action: "app.effector-fusion" },
                { id: :split, label: "Split the editor", action: "app.effector-split" },
                { id: :switches, label: "Turn the editor off", action: "app.effector-switches" },
                { id: :solubility, label: "Solubility and charge",
                  action: "app.effector-solubility" },
                { id: :coding, label: "Coding sequence", action: "app.effector-coding" }
              ] },
            { label: "Consequence",
              commands: [
                { id: :transcript, label: "Transcript and decay",
                  action: "app.consequence-transcript" },
                { id: :truncation, label: "Surviving product",
                  action: "app.consequence-truncation" },
                { id: :bystanders, label: "Bystander edits",
                  action: "app.consequence-bystanders" },
                { id: :regulation, label: "Regulation around the edit",
                  action: "app.consequence-regulation" },
                { id: :silencing, label: "Silencing risk", action: "app.consequence-silencing" },
                { id: :alleles, label: "Alleles by consequence",
                  action: "app.consequence-alleles" }
              ] },
            { label: "Immunity",
              commands: [
                { id: :epitopes, label: "Epitope map", action: "app.immunity-epitopes" },
                { id: :neoantigens, label: "Neoantigens from the edit",
                  action: "app.immunity-neoantigens" },
                { id: :deimmunise, label: "Remove an epitope",
                  action: "app.immunity-deimmunise" },
                { id: :immunity, label: "Pre-existing immunity",
                  action: "app.immunity-prior" },
                { id: :ligandome, label: "Immunopeptidomics",
                  action: "app.immunity-ligandome" }
              ] }
          ]
        },
        {
          id: :construct, label: "Construct",
          groups: [
            { label: "Donor",
              commands: [{ id: :donor, label: "Donor", action: "app.construct-donor" }] },
            { label: "Cloning",
              commands: [
                { id: :plasmid, label: "Plasmid editor", action: "app.construct-plasmid" },
                { id: :digest, label: "Digest", action: "app.construct-digest" },
                { id: :assemble, label: "Assembly", action: "app.construct-assemble" },
                { id: :primers, label: "Primers", action: "app.construct-primers" }
              ] },
            { label: "Parts",
              commands: [
                { id: :cassette, label: "Cassette", action: "app.construct-cassette" }
              ] },
            { label: "Sequence",
              commands: [
                { id: :optimise, label: "Codon optimise", action: "app.construct-optimise" },
                { id: :synthesis, label: "Synthesis difficulty",
                  action: "app.construct-synthesis" },
                { id: :export, label: "Export", action: "app.construct-export" }
              ] }
          ]
        },
        {
          id: :delivery, label: "Delivery",
          groups: [
            { label: "Payload",
              commands: [{ id: :payload, label: "Payload", action: "app.delivery-payload" }] },
            { label: "Vector",
              commands: [
                { id: :aav, label: "AAV", action: "app.delivery-aav" },
                { id: :lnp, label: "LNP", action: "app.delivery-lnp" },
                { id: :gold, label: "CRISPR-Gold", action: "app.delivery-gold" },
                { id: :integrating, label: "Integration risk",
                  action: "app.delivery-integration" }
              ] },
            { label: "Bench",
              commands: [{ id: :electroporation, label: "Electroporation",
                           action: "app.delivery-electroporation" }] },
            { label: "Animal",
              commands: [
                { id: :animal_dose, label: "Animal dose", action: "app.delivery-animal" },
                { id: :biodistribution, label: "Biodistribution",
                  action: "app.delivery-biodistribution" }
              ] }
          ]
        },
        {
          id: :validation, label: "Validation",
          groups: [
            { label: "Sanger",
              commands: [
                { id: :tide, label: "TIDE / ICE", action: "app.validation-tide" },
                { id: :cleavage, label: "T7E1 gel", action: "app.validation-cleavage" }
              ] },
            { label: "NGS",
              commands: [
                { id: :amplicon, label: "Amplicon NGS", action: "app.validation-amplicon" },
                { id: :measured, label: "Measured off-targets", action: "app.validation-measured" },
                { id: :structural, label: "Structural events", action: "app.validation-structural" }
              ] },
            { label: "Response",
              commands: [
                { id: :p53, label: "p53 response", action: "app.validation-p53" },
                { id: :readout, label: "Functional readout", action: "app.validation-readout" }
              ] },
            { label: "Multi-omic",
              commands: [
                { id: :assays, label: "Validation assays", action: "app.multiomic-assays" },
                { id: :phasing, label: "Phase the edit", action: "app.multiomic-phasing" },
                { id: :peptides, label: "Peptide coverage",
                  action: "app.multiomic-peptides" },
                { id: :mosaic, label: "What the mean hides", action: "app.multiomic-mosaic" },
                { id: :modified, label: "Modified bases",
                  action: "app.multiomic-modified" }
              ] },
            { label: "Pipelines",
              commands: [
                { id: :tools, label: "Analysis programs", action: "app.analysis-tools" },
                { id: :database, label: "Search database", action: "app.analysis-database" },
                { id: :methylome, label: "Epigenetics workflow",
                  action: "app.analysis-methylome" },
                { id: :spectra, label: "Proteomics route", action: "app.analysis-spectra" },
                { id: :provenance, label: "What the run records",
                  action: "app.analysis-provenance" }
              ] },
            { label: "Product",
              commands: [
                { id: :attributes, label: "Quality attributes",
                  action: "app.product-attributes" },
                { id: :impurities, label: "What else is in the vial",
                  action: "app.product-impurities" },
                { id: :stability, label: "Sequence liabilities",
                  action: "app.product-stability" },
                { id: :biomarkers, label: "Patient biomarkers",
                  action: "app.product-biomarkers" },
                { id: :durability, label: "Does the effect hold",
                  action: "app.product-durability" }
              ] },
            { label: "Integration",
              commands: [
                { id: :chain, label: "The causal chain",
                  action: "app.integration-chain" },
                { id: :disagree, label: "Where the levels disagree",
                  action: "app.integration-disagree" },
                { id: :allelic, label: "The two alleles apart",
                  action: "app.integration-allelic" },
                { id: :verify, label: "Does it hold, at three levels",
                  action: "app.integration-verify" },
                { id: :threshold, label: "How much protein was needed",
                  action: "app.integration-threshold" }
              ] },
            { label: "Browser",
              commands: [
                { id: :browse, label: "The tracks over this locus",
                  action: "app.browser-browse" },
                { id: :heatmap, label: "Methylation read by read",
                  action: "app.browser-heatmap" },
                { id: :contacts, label: "Contacts and what is in reach",
                  action: "app.browser-contacts" },
                { id: :residues, label: "The variants on the structure",
                  action: "app.browser-residues" },
                { id: :linear, label: "The protein on one ruler",
                  action: "app.browser-linear" },
                { id: :ions, label: "The spectrum, annotated",
                  action: "app.browser-ions" }
              ] }
          ]
        },
        {
          id: :model, label: "Model",
          groups: [
            { label: "Structure",
              commands: [
                { id: :fetch_structure, label: "Fetch structure", action: "app.model-fetch" },
                { id: :complex, label: "Complex", action: "app.model-complex" },
                { id: :viewer, label: "Viewer", action: "app.model-viewer" }
              ] },
            { label: "Energetics",
              commands: [
                { id: :hybridisation, label: "Duplex energy", action: "app.model-hybridisation" },
                { id: :folding, label: "Guide folding", action: "app.model-folding" },
                { id: :mfe, label: "RNA fold", action: "app.model-mfe" },
                { id: :ensemble, label: "RNA ensemble", action: "app.model-ensemble" },
                { id: :opening, label: "Opening energy", action: "app.model-opening" },
                { id: :secondary, label: "Secondary structure", action: "app.model-secondary" }
              ] },
            { label: "Simulation",
              commands: [
                { id: :dynamics, label: "MD input", action: "app.model-dynamics" },
                { id: :kinetics, label: "Kinetics", action: "app.model-kinetics" }
              ] }
          ]
        },
        {
          id: :notebook, label: "Notebook",
          groups: [
            { label: "Record",
              commands: [
                { id: :add_construct, label: "Add construct", action: "app.notebook-add-construct" },
                { id: :add_experiment, label: "Add experiment", action: "app.notebook-add-experiment" },
                { id: :register, label: "Register", action: "app.notebook-register" }
              ] },
            { label: "Protocols",
              commands: [
                { id: :protocol, label: "Protocol", action: "app.notebook-protocol" },
                { id: :inventory, label: "Inventory", action: "app.notebook-inventory" },
                { id: :passages, label: "Passages", action: "app.notebook-passages" }
              ] },
            { label: "Reproducibility",
              commands: [
                { id: :pipeline, label: "Pipeline", action: "app.notebook-pipeline" },
                { id: :trail, label: "Audit trail", action: "app.notebook-trail" }
              ] },
            { label: "Report",
              commands: [{ id: :export_report, label: "Export report",
                           action: "app.notebook-report" }] }
          ]
        },
        {
          id: :safety, label: "Safety",
          groups: [
            { label: "Gate",
              commands: [
                { id: :run_gate, label: "Run gate", action: "app.safety-gate" },
                { id: :show_flags, label: "Flags", action: "app.safety-flags" }
              ] },
            { label: "Records",
              commands: [{ id: :audit_trail, label: "Audit trail", action: "app.safety-audit" }] },
            { label: "Law",
              commands: [
                { id: :regulatory_path, label: "Regulatory path", action: "app.safety-legal" },
                { id: :programme, label: "Programme", action: "app.safety-programme" }
              ] },
            { label: "Compliance",
              commands: [
                { id: :gmo, label: "GMO", action: "app.safety-gmo" },
                { id: :consent, label: "Consent", action: "app.safety-consent" },
                { id: :privacy, label: "Genetic data", action: "app.safety-privacy" },
                { id: :committee, label: "Committee", action: "app.safety-committee" },
                { id: :packet, label: "Packet", action: "app.safety-packet" }
              ] }
          ]
        },
        {
          id: :programme, label: "Programme",
          groups: [
            { label: "Path",
              commands: [
                { id: :milestones, label: "Milestones", action: "app.programme-milestones" },
                { id: :gate, label: "Go / no-go", action: "app.programme-gate" }
              ] },
            { label: "Evidence",
              commands: [
                { id: :animal_models, label: "Animal models", action: "app.programme-models" },
                { id: :safety_studies, label: "Safety studies", action: "app.programme-studies" }
              ] },
            { label: "Planning",
              commands: [
                { id: :estimate, label: "Time and cost", action: "app.programme-estimate" },
                { id: :dossier, label: "Dossier", action: "app.programme-dossier" }
              ] }
          ]
        }
      ].freeze
    end
  end
end
