# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require "spec_helper"
require "rbbiolab"
require "tmpdir"

# Module 16's first half: repression and activation without a double-strand
# break. What these examples check is mostly not arithmetic — it is that the
# promises of the version hold in code: the gate still refuses, the start site
# is never chosen silently, and nothing anywhere promises a fold-change.
RSpec.describe "epigenome editing" do
  subject(:planner) { RbBioLab::Design::EpigenomeEdit }

  let(:effectors) { RbBioLab::Epigenome::Effectors }
  let(:promoter) { RbBioLab::Epigenome::Promoter }
  let(:sequence) do
    srand(11)
    Array.new(1_500) { %w[A C G T].sample }.join
  end
  let(:directory) { @directory }
  let(:site) do
    promoter.gene(promoter.read_annotation(write("tss.bed", "chr11\t17741000\t17741001\tMYOD1\t0\t+")),
                  "MYOD1").dominant
  end

  around do |example|
    Dir.mktmpdir("epigenome-editing") do |path|
      @directory = path
      example.run
    end
  end

  def write(name, content)
    path = File.join(directory, name)
    File.write(path, "#{content}\n")
    path
  end

  def plan(effector: :"ZIM3-KRAB", cell_type: :k562, **options)
    planner.plan(sequence, site: site, effector: effector, cell_type: cell_type,
                           gene: "MYOD1", offset: site.position - 700, **options)
  end

  describe "the effector catalogue" do
    it "says what each domain was shown to do and in what system" do
      effectors::REGISTRY.each_value do |effector|
        expect(effector.shown).not_to be_empty
        expect(effector.system).not_to be_empty
        expect(effector.citation).to match(/\d{4}/)
      end
    end

    it "carries an evidence level on every entry, not a bare assertion" do
      expect(effectors::REGISTRY.each_value.map { |e| e.claim.level.name }.uniq)
        .to all(be_one_of(RbBioLab::Evidence.names))
    end

    it "promises no fold-change anywhere in the catalogue" do
      text = effectors::REGISTRY.each_value.flat_map { |e| [e.shown, e.note, e.fusion] }.join(" ")
      expect(text).not_to match(/\d+(\.\d+)?[- ]?fold/i)
      expect(effectors::NO_FOLD_CHANGE).to include("No fold-change is predicted")
    end

    it "says that no double-strand break is not no risk" do
      expect(effectors::NO_BREAK_IS_NOT_NO_RISK)
        .to include("a different risk profile, not the absence of risk")
    end

    it "names p300 as the activator shown to work from a distal element" do
      expect(effectors.distal.map(&:name)).to eq([:p300])
    end

    it "offers only a repressor or p300 for an enhancer" do
      expect(effectors.fits?(:p300, :enhancer)).to be true
      expect(effectors.fits?(:"ZIM3-KRAB", :enhancer)).to be true
      expect(effectors.fits?(:VPR, :enhancer)).to be false
      expect(effectors.fits?(:VPR, :promoter)).to be true
    end
  end

  describe "start sites" do
    it "reads annotation and CAGE, and marks which was measured" do
      annotated = promoter.read_annotation(write("a.bed", "chr11\t17741000\t17741001\tMYOD1\t0\t+"))
      measured = promoter.read_cage(write("c.bed", "chr11\t17741000\t17741001\tMYOD1\t413\t+"),
                                    cell_type: :k562)
      expect(annotated.first.measured?).to be false
      expect(measured.first.support).to eq(413)
      expect(measured.first.claim.to_s).to include("413 CAGE tags")
    end

    it "keeps every start site of a gene and says choosing one is a guess" do
      sites = promoter.read_annotation(write("two.bed", <<~BED.strip))
        chr11\t17741000\t17741001\tMYOD1.1\t0\t+
        chr11\t17745000\t17745001\tMYOD1.2\t0\t+
      BED
      gene = promoter.gene(sites, "MYOD1")
      expect(gene.sites.length).to eq(2)
      expect(gene).to be_ambiguous
      expect(gene.warnings.join(" ")).to include("A single position here is a guess")
    end

    it "treats start sites within one promoter as one choice" do
      sites = promoter.read_annotation(write("near.bed", <<~BED.strip))
        chr11\t17741000\t17741001\tMYOD1.1\t0\t+
        chr11\t17741040\t17741041\tMYOD1.2\t0\t+
      BED
      expect(promoter.gene(sites, "MYOD1")).not_to be_ambiguous
    end

    it "measures distance along the gene's own direction of transcription" do
      minus = promoter::Site.new(gene: "X", chromosome: "chr1", position: 1_000, strand: :minus,
                                 source: "t", evidence: :inferred)
      expect(promoter.distance(minus, 900)).to eq(100)
      expect(promoter.distance(minus, 1_100)).to eq(-100)
    end

    it "refuses a CAGE file with no biosample, because the cells are the measurement" do
      expect do
        promoter.read_cage(write("c2.bed", "chr11\t1\t2\tMYOD1\t5\t+"), cell_type: nil)
      end.to raise_error(RbBioLab::Error, /cell type|biosample/i)
    end
  end

  describe "placing an effector" do
    it "ranks by placement first and keeps the guide's own score beside it" do
      placed = plan(top: 3).guides
      expect(placed).not_to be_empty
      expect(placed).to all(be_in_window)
      expect(placed.first.on_target).to be_between(0.0, 1.0)
    end

    it "spreads a panel across the window instead of clustering on one point" do
      distances = planner.combination(plan, size: 3).map(&:distance)
      expect(distances.combination(2).map { |a, b| (a - b).abs }.min)
        .to be >= RbBioLab::Design::EpigenomeEdit::SPACING
    end

    it "lists candidates outside the window when asked, with their distance" do
      outside = plan(window_only: false).guides.reject(&:in_window?)
      expect(outside).not_to be_empty
      expect(outside.first.notes.join(" ")).to include("expect no effect")
    end

    it "says the dose question for an activator is how much, not whether" do
      expect(plan(effector: :VPR).warnings.join(" ")).to include("how much, not whether")
    end

    it "warns that repression can spread to a neighbour" do
      expect(plan.warnings.join(" ")).to include("spread beyond the gene aimed at")
    end

    it "carries the no-break and no-fold-change sentences on every plan" do
      %i[VPR ZIM3-KRAB p300 SID].each do |effector|
        warnings = plan(effector: effector).warnings.join(" ")
        expect(warnings).to include("not the absence of risk")
        expect(warnings).to include("No fold-change is predicted")
      end
    end

    it "refuses a germline context exactly as a nuclease design does" do
      %i[zygote embryo germline].each do |context|
        expect { plan(cell_type: context) }
          .to raise_error(RbBioLab::SafetyRefusal, /germline/i)
      end
    end

    it "refuses the germline context before it looks the biosample up" do
      expect { plan(cell_type: :zygote) }.to raise_error(RbBioLab::SafetyRefusal)
      expect { plan(cell_type: :not_a_cell_line) }
        .to raise_error(RbBioLab::UnknownComponentError)
    end

    it "refuses to work without a cell type at all" do
      expect { plan(cell_type: nil) }.to raise_error(RbBioLab::Error)
    end
  end

  describe "aiming at an element instead of a promoter" do
    let(:element) do
      RbBioLab::Epigenome::Interval.new(chromosome: "chr11", start: 0, stop: 600, name: "enhancer")
    end

    def element_plan(effector)
      planner.element_plan(sequence, element: element, effector: effector, cell_type: :k562,
                                     gene: "MYOD1", top: 3)
    end

    it "places guides inside the element" do
      expect(element_plan(:p300).guides).not_to be_empty
      expect(element_plan(:p300).guides).to all(be_in_window)
    end

    it "allows a repressor at an element, which blocks what the element does" do
      expect(element_plan(:"ZIM3-KRAB").guides).not_to be_empty
    end

    it "refuses an activator that was only characterised at promoters" do
      expect { element_plan(:VPR) }
        .to raise_error(RbBioLab::ValidationError, /characterised at promoters/)
    end

    it "says an element is assigned to a gene by evidence, not by proximity" do
      expect(element_plan(:p300).warnings.join(" ")).to include("by evidence, not by proximity")
    end
  end

  # Helper matchers, so the examples above read as the promises they check.
  matcher :be_in_window do
    match(&:in_window?)
  end

  matcher :be_one_of do |allowed|
    match { |value| allowed.include?(value) }
  end
end
