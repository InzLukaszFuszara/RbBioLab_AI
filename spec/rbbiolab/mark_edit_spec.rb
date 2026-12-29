# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require "spec_helper"
require "rbbiolab"
require "tmpdir"

# Module 16's second half: writing and erasing a mark, the architecture a
# boundary holds up, and the off-target question this modality has of its own.
# What these examples mostly check is that the honest sentences are attached
# where they belong and the dishonest ones are absent.
RSpec.describe "writing and erasing a mark" do
  subject(:planner) { RbBioLab::Design::MarkEdit }

  let(:writers) { RbBioLab::Epigenome::Writers }
  let(:binding_model) { RbBioLab::Epigenome::Binding }
  let(:neighbourhood) { RbBioLab::Epigenome::Neighbourhood }
  let(:directory) { @directory }
  let(:sequence) do
    srand(17)
    Array.new(2_000) { %w[A C G T].sample }.join
  end
  let(:start_sites) do
    RbBioLab::Epigenome::Promoter.read_annotation(
      write("genes.bed", "chr11\t17741000\t17741001\tMYOD1\t0\t+\n" \
                         "chr11\t17741400\t17741401\tNEIGH\t0\t-\n" \
                         "chr11\t17760000\t17760001\tFARAWAY\t0\t+")
    )
  end
  let(:domains) do
    RbBioLab::Epigenome::Architecture.read_domains(
      write("dom.bed", "chr11\t17700000\t17800000\tTAD1\t0\t."), cell_type: :k562
    )
  end

  around do |example|
    Dir.mktmpdir("mark-edit") do |path|
      @directory = path
      example.run
    end
  end

  def write(name, content)
    path = File.join(directory, name)
    File.write(path, "#{content}\n")
    path
  end

  def plan(writer: :CRISPRoff, cell_type: :k562, **options)
    planner.plan(sequence, writer: writer, cell_type: cell_type, gene: "MYOD1",
                           chromosome: "chr11", offset: 17_740_400, position: 17_741_000,
                           start_sites: start_sites, top: 3, **options)
  end

  describe "the catalogue" do
    it "says what each writer was shown to do, in what system, with a citation" do
      writers::REGISTRY.each_value do |writer|
        expect(writer.shown).not_to be_empty
        expect(writer.system).not_to be_empty
        expect(writer.citation).to match(/\d{4}/)
      end
    end

    it "reports durability as the interval it was measured over" do
      expect(writers[:CRISPRoff].measured_for).to include("cell divisions")
      expect(writers[:CRISPRoff].durability_note).to include("not as permanence")
    end

    it "never calls a silencing permanent" do
      text = writers::REGISTRY.each_value.flat_map { |w| [w.shown, w.note, w.durability_note] }
      expect(text.join(" ")).not_to match(/permanent|forever|irreversible/i)
    end

    it "says heritable means through cell division, not between people" do
      expect(writers[:CRISPRoff].durability_note).to include("mitotic")
      expect(writers::MITOTIC_NOT_MEIOTIC)
        .to include("does not mean inherited by anyone's children")
      expect(writers::MITOTIC_NOT_MEIOTIC).to include("contested")
    end

    it "states durability as a design choice with what to record beside it" do
      lines = writers.durability_choice(:CRISPRoff).join(" ")
      expect(lines).to include("plan the reversal before running it")
      expect(writers.durability_choice(:LSD1).join(" ")).to include("reversible choice")
    end

    it "carries each writer's own reported spread" do
      expect(writers[:EZH2].spread).to be > writers[:"DNMT3A-3L"].spread
      expect(writers.spread_around(:EZH2, 1_000)).to cover(1_000 + writers[:EZH2].spread)
    end
  end

  describe "a mark plan" do
    it "reports the CpGs in reach and how many the rule of thumb asks for" do
      density = plan.density
      expect(density.cpgs).to be_positive
      expect(density.needed).to eq((density.cpgs * planner::SILENCING_FRACTION).ceil)
    end

    it "labels the thinnest number as inferred and says why" do
      claim = plan.claims.find { |item| item.statement.include?("would carry the mark") }
      expect(claim.level.name).to eq(:inferred)
      expect(plan.warnings.join(" ")).to include("is not settled")
    end

    it "lists the genes inside the mark's spread without being asked" do
      expect(plan.neighbours.map(&:gene)).to contain_exactly("MYOD1", "NEIGH")
      expect(plan.neighbours.map(&:gene)).not_to include("FARAWAY")
    end

    it "says the spread is an estimate, not a prediction of what will change" do
      expect(plan.warnings.join(" ")).to include("the genes to measure, not as a prediction")
    end

    it "warns when a methyltransferase has little to write on" do
      poor = planner.plan("AT" * 500, writer: :"DNMT3A-3L", cell_type: :k562, gene: "MYOD1",
                                      chromosome: "chr11", offset: 0, position: 500)
      expect(poor.density).to be_sparse
      expect(poor.warnings.join(" ")).to include("had no substrate rather than no activity")
    end

    it "carries the no-fold-change and no-break sentences" do
      expect(plan.warnings.join(" ")).to include("No fold-change is predicted")
      expect(plan.warnings.join(" ")).to include("not the absence of risk")
    end

    it "says when no domain file was given, rather than implying the target is alone" do
      expect(plan.claims.map(&:statement).join(" ")).to include("no contact domains were given")
      expect(plan(domains: domains).claims.map(&:statement).join(" "))
        .not_to include("no contact domains were given")
    end

    it "refuses a germline context exactly as a nuclease design does" do
      expect { plan(cell_type: :zygote) }.to raise_error(RbBioLab::SafetyRefusal, /germline/i)
    end

    it "refuses to run without a cell type" do
      expect { plan(cell_type: nil) }.to raise_error(RbBioLab::Error)
    end
  end

  describe "a domain boundary" do
    it "lists every gene in the domain, because a boundary is shared" do
      answer = planner.boundary_plan(domains, start_sites, cell_type: :k562,
                                                           chromosome: "chr11",
                                                           position: 17_700_000)
      expect(answer[:neighbours].map(&:gene)).to include("MYOD1", "NEIGH", "FARAWAY")
      expect(answer[:warnings].join(" ")).to include("not a single-gene intervention")
    end

    it "answers with an empty list rather than a guess where no domain covers it" do
      answer = planner.boundary_plan(domains, start_sites, cell_type: :k562,
                                                           chromosome: "chr2", position: 10)
      expect(answer[:neighbours]).to be_empty
    end

    it "refuses a germline context" do
      expect do
        planner.boundary_plan(domains, start_sites, cell_type: :embryo, chromosome: "chr11",
                                                    position: 17_700_000)
      end.to raise_error(RbBioLab::SafetyRefusal)
    end
  end

  describe "where a dead Cas protein binds" do
    let(:reference) do
      srand(5)
      Array.new(6_000) { %w[A C G T].sample }.join
    end
    let(:guide) do
      RbBioLab::Design::GuideFinder.new
                                   .candidates(RbBioLab::Sequence.new(reference[0, 300],
                                                                      id: "chr11"),
                                               nuclease: :SpCas9).first
    end

    it "tolerates more mismatches than a cleavage scan does" do
      expect(binding_model::TOLERANCE).to be > 4
      wide = binding_model.sites(guide, reference, cell_type: :k562).length
      narrow = binding_model.sites(guide, reference, cell_type: :k562, tolerance: 3).length
      expect(wide).to be >= narrow
    end

    it "says it is not the nuclease model, on every answer" do
      sites = binding_model.sites(guide, reference, cell_type: :k562)
      expect(binding_model.caution(sites).join(" "))
        .to include("A specificity score from the nuclease designer is the wrong model here")
    end

    it "offers no single specificity score for binding" do
      expect(binding_model).not_to respond_to(:specificity)
      expect(binding_model).not_to respond_to(:score)
    end

    it "says a count is not a measurement of occupancy" do
      sites = binding_model.sites(guide, reference, cell_type: :k562)
      expect(binding_model.caution(sites).join(" ")).to include("not a measurement of occupancy")
      expect(binding_model.claims(sites, cell_type: :k562).first.level.name).to eq(:inferred)
    end

    it "says the effector travels with the protein" do
      expect(binding_model::EFFECTOR_TRAVELS)
        .to include("Wherever dCas9 lands, the effector lands with it")
    end

    it "marks the sites that sit near a start site" do
      near = RbBioLab::Epigenome::Promoter::Site.new(gene: "X", chromosome: "chr11",
                                                     position: 0, strand: :plus,
                                                     source: "t", evidence: :inferred)
      sites = binding_model.sites(guide, reference, cell_type: :k562, start_sites: [near],
                                                    window: 10_000)
      expect(binding_model.at_promoters(sites).length).to be_positive
    end

    it "refuses to scan without a cell type" do
      expect { binding_model.sites(guide, reference, cell_type: nil) }
        .to raise_error(RbBioLab::Error)
    end
  end
end
