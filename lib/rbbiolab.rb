# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require_relative "rbbiolab/version"
require_relative "rbbiolab/plugins"
require_relative "rbbiolab/errors"
require_relative "rbbiolab/sequence"
require_relative "rbbiolab/codon_table"
require_relative "rbbiolab/native"
require_relative "rbbiolab/io"
require_relative "rbbiolab/io/fasta"
require_relative "rbbiolab/io/genbank"
require_relative "rbbiolab/io/sbol"
require_relative "rbbiolab/io/order_sheet"
require_relative "rbbiolab/design"
require_relative "rbbiolab/design/nuclease"
require_relative "rbbiolab/design/guide"
require_relative "rbbiolab/design/guide_finder"
require_relative "rbbiolab/design/scoring"
require_relative "rbbiolab/design/off_target"
require_relative "rbbiolab/design/variant_overlay"
require_relative "rbbiolab/design/mechanism"
require_relative "rbbiolab/design/target"
require_relative "rbbiolab/design/strategy"
require_relative "rbbiolab/design/base_editor"
require_relative "rbbiolab/design/prime_editor"
require_relative "rbbiolab/design/repair_outcome"
require_relative "rbbiolab/design/donor"
require_relative "rbbiolab/design/donor/blocking"
require_relative "rbbiolab/cloning"
require_relative "rbbiolab/cloning/enzyme"
require_relative "rbbiolab/cloning/plasmid"
require_relative "rbbiolab/cloning/elements"
require_relative "rbbiolab/cloning/codon_optimiser"
require_relative "rbbiolab/cloning/primer"
require_relative "rbbiolab/cloning/assembly"
require_relative "rbbiolab/cloning/structure"
require_relative "rbbiolab/cloning/parts"
require_relative "rbbiolab/cloning/cassette"
require_relative "rbbiolab/delivery"
require_relative "rbbiolab/delivery/payload"
require_relative "rbbiolab/delivery/aav"
require_relative "rbbiolab/delivery/lnp"
require_relative "rbbiolab/delivery/integrating"
require_relative "rbbiolab/delivery/dose"
require_relative "rbbiolab/delivery/animal"
require_relative "rbbiolab/delivery/gold"
require_relative "rbbiolab/delivery/biodistribution"
require_relative "rbbiolab/assay"
require_relative "rbbiolab/assay/alignment"
require_relative "rbbiolab/assay/amplicon"
require_relative "rbbiolab/assay/sanger"
require_relative "rbbiolab/assay/tide"
require_relative "rbbiolab/assay/mismatch_cleavage"
require_relative "rbbiolab/assay/empirical_off_target"
require_relative "rbbiolab/assay/structural"
require_relative "rbbiolab/assay/response"
require_relative "rbbiolab/assay/functional"
require_relative "rbbiolab/model"
require_relative "rbbiolab/model/structure"
require_relative "rbbiolab/model/secondary_structure"
require_relative "rbbiolab/model/complex"
require_relative "rbbiolab/model/energetics"
require_relative "rbbiolab/model/folding"
require_relative "rbbiolab/model/ensemble"
require_relative "rbbiolab/model/dynamics"
require_relative "rbbiolab/model/kinetics"
require_relative "rbbiolab/render/molecular_view"
require_relative "rbbiolab/design/chromatin"
require_relative "rbbiolab/design/epigenome_edit"
require_relative "rbbiolab/design/mark_edit"
require_relative "rbbiolab/design/modulator"
require_relative "rbbiolab/design/integrase"
require_relative "rbbiolab/data/source"
require_relative "rbbiolab/data/cache"
require_relative "rbbiolab/data/assembly"
require_relative "rbbiolab/data/client"
require_relative "rbbiolab/io/gff3"
require_relative "rbbiolab/io/vcf"
require_relative "rbbiolab/io/sam"
require_relative "rbbiolab/io/fastq"
require_relative "rbbiolab/evidence"
require_relative "rbbiolab/epigenome/cell_type"
require_relative "rbbiolab/epigenome/track"
require_relative "rbbiolab/epigenome/marks"
require_relative "rbbiolab/epigenome/accessibility"
require_relative "rbbiolab/epigenome/methylation"
require_relative "rbbiolab/epigenome/architecture"
require_relative "rbbiolab/epigenome/regulatory"
require_relative "rbbiolab/epigenome/repeats"
require_relative "rbbiolab/epigenome/clocks"
require_relative "rbbiolab/epigenome/effectors"
require_relative "rbbiolab/epigenome/promoter"
require_relative "rbbiolab/epigenome/binding"
require_relative "rbbiolab/epigenome/writers"
require_relative "rbbiolab/epigenome/neighbourhood"
require_relative "rbbiolab/proteome"
require_relative "rbbiolab/proteome/catalogue"
require_relative "rbbiolab/proteome/features"
require_relative "rbbiolab/proteome/abundance"
require_relative "rbbiolab/proteome/interactions"
require_relative "rbbiolab/effector"
require_relative "rbbiolab/effector/domains"
require_relative "rbbiolab/effector/fusion"
require_relative "rbbiolab/effector/split"
require_relative "rbbiolab/effector/control"
require_relative "rbbiolab/effector/properties"
require_relative "rbbiolab/effector/coding"
require_relative "rbbiolab/consequence"
require_relative "rbbiolab/consequence/protein"
require_relative "rbbiolab/consequence/truncation"
require_relative "rbbiolab/consequence/bystander"
require_relative "rbbiolab/consequence/regulatory"
require_relative "rbbiolab/consequence/position"
require_relative "rbbiolab/consequence/alleles"
require_relative "rbbiolab/immunogenicity"
require_relative "rbbiolab/immunogenicity/prior_immunity"
require_relative "rbbiolab/immunogenicity/predictors"
require_relative "rbbiolab/immunogenicity/epitopes"
require_relative "rbbiolab/immunogenicity/neoantigens"
require_relative "rbbiolab/immunogenicity/deimmunisation"
require_relative "rbbiolab/immunogenicity/peptidomics"
require_relative "rbbiolab/validation"
require_relative "rbbiolab/validation/catalogue"
require_relative "rbbiolab/validation/long_read"
require_relative "rbbiolab/validation/modified_bases"
require_relative "rbbiolab/validation/proteotypic"
require_relative "rbbiolab/validation/mosaic"
require_relative "rbbiolab/analysis"
require_relative "rbbiolab/analysis/tools"
require_relative "rbbiolab/analysis/variant_fasta"
require_relative "rbbiolab/analysis/epigenetics"
require_relative "rbbiolab/analysis/proteomics"
require_relative "rbbiolab/analysis/provenance"
require_relative "rbbiolab/product"
require_relative "rbbiolab/product/attributes"
require_relative "rbbiolab/product/impurities"
require_relative "rbbiolab/product/stability"
require_relative "rbbiolab/product/biomarkers"
require_relative "rbbiolab/product/durability"
require_relative "rbbiolab/integration"
require_relative "rbbiolab/integration/chain"
require_relative "rbbiolab/integration/disagreement"
require_relative "rbbiolab/integration/allelic"
require_relative "rbbiolab/integration/verification"
require_relative "rbbiolab/integration/threshold"
require_relative "rbbiolab/crop"
require_relative "rbbiolab/crop/genomes"
require_relative "rbbiolab/crop/homoeologs"
require_relative "rbbiolab/crop/excision"
require_relative "rbbiolab/crop/elements"
require_relative "rbbiolab/livestock"
require_relative "rbbiolab/livestock/breeds"
require_relative "rbbiolab/livestock/haplotype"
require_relative "rbbiolab/livestock/founder"
require_relative "rbbiolab/livestock/carriers"
require_relative "rbbiolab/splicing"
require_relative "rbbiolab/browser"
require_relative "rbbiolab/browser/view"
require_relative "rbbiolab/browser/input"
require_relative "rbbiolab/browser/tracks"
require_relative "rbbiolab/browser/methylation_map"
require_relative "rbbiolab/browser/contacts"
require_relative "rbbiolab/browser/structure_view"
require_relative "rbbiolab/browser/protein_view"
require_relative "rbbiolab/browser/spectrum"
require_relative "rbbiolab/safety/gate"
require_relative "rbbiolab/safety/jurisdiction"
require_relative "rbbiolab/safety/gmo"
require_relative "rbbiolab/safety/consent"
require_relative "rbbiolab/safety/data_protection"
require_relative "rbbiolab/safety/ethics"
require_relative "rbbiolab/safety/programme"
require_relative "rbbiolab/safety/packet"
require_relative "rbbiolab/project"
require_relative "rbbiolab/project/upgrade"
require_relative "rbbiolab/lab"
require_relative "rbbiolab/lab/protocol"
require_relative "rbbiolab/lab/inventory"
require_relative "rbbiolab/lab/sample"
require_relative "rbbiolab/lab/audit"
require_relative "rbbiolab/lab/register"
require_relative "rbbiolab/lab/pipeline"
require_relative "rbbiolab/lab/pdf"
require_relative "rbbiolab/lab/report"
require_relative "rbbiolab/translate"
require_relative "rbbiolab/translate/milestone"
require_relative "rbbiolab/translate/animal_model"
require_relative "rbbiolab/translate/toxicology"
require_relative "rbbiolab/translate/decision"
require_relative "rbbiolab/translate/estimate"
require_relative "rbbiolab/translate/dossier"
require_relative "rbbiolab/gui"
require_relative "rbbiolab/gui/ribbon"
require_relative "rbbiolab/gui/wizard"
require_relative "rbbiolab/render/png"
require_relative "rbbiolab/render/device"
require_relative "rbbiolab/render/vulkan"
require_relative "rbbiolab/render/genome_tracks"
require_relative "rbbiolab/render/plasmid_map"
require_relative "rbbiolab/visual/reporter"
require_relative "rbbiolab/visual/diff"

# RbBioLab AI — a desktop workbench for in-silico genome-editing design.
#
# The main program is Ruby; the compute kernels are Rust loaded through
# +Fiddle+; the GUI is GTK4 and is required lazily, so the library, the CLI and
# the test suite run headless. See KNOWLEDGE.md for the project rules and
# ROADMAP.md for what each version covers.
#
#   require "rbbiolab"
#
#   sequence = RbBioLab::IO::Fasta.read("examples/HBB_exon1.fa").first
#   guides   = RbBioLab.design_guides(sequence, nuclease: :SpCas9, top: 5)
#   guides.first[:guide].label
#
# Every design passes RbBioLab::Safety::Gate before it may advance; germline
# editing is refused and the refusal cannot be overridden.
module RbBioLab
  # The research-use-only statement, re-exported for convenience.
  RESEARCH_USE_ONLY = Safety::RESEARCH_USE_ONLY

  module_function

  # :call-seq:
  #   RbBioLab.capabilities -> hash
  #
  # What this installation can do: the native kernels, the render backend and
  # whether the GTK4 bindings are installed.
  def capabilities
    {
      version: VERSION,
      ruby: RUBY_DESCRIPTION,
      native: Native.capabilities,
      render: Render::Vulkan.new.device,
      vulkan: Render::Device.diagnosis,
      gui: gui_available?
    }
  end

  # :call-seq:
  #   RbBioLab.gui_available? -> true or false
  #
  # True when the GTK4 bindings load **and** initialise. Loading +gtk4+ opens a
  # connection to the display, so on a headless machine the require raises
  # +Gtk::InitError+ rather than +LoadError+; both mean the same thing to a
  # caller — this process cannot open a window — so both answer false.
  def gui_available?
    require "gtk4"
    true
  rescue LoadError, StandardError
    false
  end

  # :call-seq:
  #   RbBioLab.plan_strategy(gene:, consequence:, cell_type:, **options) -> Strategy::Plan
  #
  # The step before guide design: classify the disease mechanism, resolve the
  # target cell context and rank the editing strategies that treat it. The
  # options are those of Design::Strategy.plan.
  #
  #   plan = RbBioLab.plan_strategy(gene: "HBB", consequence: :missense,
  #                                 inheritance: :recessive, cell_type: :hspc)
  #   plan.recommended.label   # => "Point correction"
  #
  # Raises SafetyRefusal for a germline target: the gate runs before any
  # strategy is produced, so no plan exists for an edit that is refused.
  def plan_strategy(gene:, consequence:, cell_type:, **options)
    Design::Strategy.plan(gene: gene, consequence: consequence, cell_type: cell_type, **options)
  end

  # :call-seq:
  #   RbBioLab.design_guides(sequence, nuclease: :SpCas9, top: nil, reference: nil,
  #                          max_mismatches: 3, design: nil, variants: nil,
  #                          chromosome: nil, sample: nil, chromatin: nil) -> array of hash
  #
  # The end-to-end design step: find candidates, score them on-target,
  # optionally scan +reference+ for off-targets and derive a specificity,
  # optionally overlay the patient's +variants+, optionally read the chromatin
  # at each candidate's own position, then return the candidates ranked.
  #
  # Each entry is <tt>{ guide:, on_target:, specificity:, chromatin:,
  # rank_score:, off_targets:, assessment: }</tt>, where +assessment+ is the
  # Design::GuideAssessment when variants were given and +chromatin+ is the
  # Design::Chromatin::Reading when chromatin data was given, +nil+ otherwise.
  #
  # The ranking is <tt>on_target * specificity</tt>, multiplied by the
  # chromatin term where there is one. The three stay in the entry as separate
  # values and the tables show them as separate columns: a sequence score and a
  # chromatin reading disagree often, and which of them is wrong is the user's
  # question to judge, not something to settle by averaging.
  #
  # A candidate the patient's variants invalidate is ranked last and marked,
  # never dropped: the user has to see that their own genome rejected a
  # reference-based design. A candidate in closed chromatin is flagged the same
  # way and also kept. When +design+ is given it is passed through the safety
  # gate first, so a refused design produces no guides at all.
  #
  # +chromatin+ is a hash: <tt>cell_type:</tt> (required — the designer refuses
  # to rank for chromatin without one), <tt>chromosome:</tt>,
  # <tt>offset:</tt> (the 0-based genome coordinate of the sequence's first
  # base) and any of <tt>accessibility:</tt>, <tt>nucleosome:</tt>,
  # <tt>marks:</tt> and <tt>methylation:</tt> as Epigenome::Track objects.
  def design_guides(sequence, nuclease: :SpCas9, top: nil, reference: nil,
                    max_mismatches: 3, design: nil, variants: nil,
                    chromosome: nil, sample: nil, chromatin: nil)
    Safety::Gate.enforce!(design) if design

    finder = Design::GuideFinder.new
    candidates = finder.candidates(sequence, nuclease: nuclease)
    assessments = if variants
                    finder.apply_variants(candidates, variants, chromosome: chromosome,
                                                                sample: sample)
                          .to_h { |assessment| [assessment.guide, assessment] }
                  else
                    {}
                  end

    ranked = candidates.map do |guide|
      hits = reference ? Design::OffTarget.scan(guide, reference, max_mismatches: max_mismatches) : []
      on_target = Design::Scoring.on_target(guide)
      specificity = reference ? Design::OffTarget.specificity(guide, hits) : 1.0
      reading = chromatin_reading(guide, chromatin)
      {
        guide: guide, on_target: on_target, specificity: specificity,
        chromatin: reading, rank_score: on_target * specificity * (reading&.term || 1.0),
        assessment: assessments[guide], off_targets: hits.reject(&:on_target?)
      }
    end

    ranked.sort_by! { |entry| [usable_rank(entry), -entry[:rank_score], entry[:guide].start] }
    top ? ranked.first(top) : ranked
  end

  # The chromatin at one candidate's own position, or nil when the caller gave
  # no chromatin data. The cell type is required and a missing one is refused
  # by Design::Chromatin: ranking by chromatin without saying which cells it
  # was read in would be an answer nobody could check.
  def chromatin_reading(guide, chromatin)
    return nil if chromatin.nil? || chromatin.empty?

    options = chromatin.transform_keys(&:to_sym)
    Design::Chromatin.assess(guide, cell_type: options[:cell_type],
                                    chromosome: options[:chromosome] || guide.reference_id || "seq",
                                    offset: options[:offset] || 0,
                                    accessibility: options[:accessibility],
                                    nucleosome: options[:nucleosome],
                                    marks: options[:marks] || [],
                                    methylation: options[:methylation])
  end

  # Sort key that pushes a candidate the patient's variants invalidated to the
  # end of the table, below every usable one.
  def usable_rank(entry)
    assessment = entry[:assessment]
    return 0 if assessment.nil? || assessment.status == :valid
    return 1 if assessment.status == :altered

    2
  end
end
