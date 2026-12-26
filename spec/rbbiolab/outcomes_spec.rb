# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require "spec_helper"

RSpec.describe RbBioLab::Design::RepairOutcome do
  let(:sequence) { RbBioLab::IO::Fasta.read(File.join(EXAMPLES, "HBB_exon1.fa")).first }

  # A sequence with one long repeat either side of the cut, and nothing else
  # to join: the microhomology model should find that repeat and prefer it.
  # Left arm, filler, the cut, filler, the same 8-base repeat, then a tail.
  let(:planted) { RbBioLab::Sequence.new("ATGCATGCGGGGGGCCCCCCATGCATGCTTTTTTTT") }

  it "predicts a spectrum whose reported frequencies are a share of the whole" do
    prediction = described_class.predict(sequence, cut_site: 41)

    expect(prediction.outcomes).not_to be_empty
    expect(prediction.outcomes.map(&:frequency)).to all(be_between(0.0, 1.0))
    expect(prediction.outcomes.sum(&:frequency)).to be <= 1.0 + 1e-9
    expect(prediction.outcomes.map(&:frequency)).to eq(prediction.outcomes.map(&:frequency).sort.reverse)
  end

  it "sums the frameshift probability over the whole spectrum, not the reported part" do
    whole = described_class.predict(sequence, cut_site: 41, top: 100)
    few = described_class.predict(sequence, cut_site: 41, top: 3)

    expect(few.outcomes.length).to eq(3)
    expect(few.frameshift_probability).to be_within(1e-9).of(whole.frameshift_probability)
    expect(few.frameshift_probability).to be_between(0.0, 1.0)
  end

  it "finds a planted microhomology and makes it the most likely product" do
    prediction = described_class.predict(planted, cut_site: 20)

    expect(prediction.most_likely.homology).to eq("ATGCATGC")
    expect(prediction.most_likely.deletion).to eq(20)
    expect(prediction.most_likely.label).to include("MH 8 nt")
  end

  it "counts a repeat nested in a longer one once, keeping the longest" do
    prediction = described_class.predict(planted, cut_site: 20, top: 100)
    same_product = prediction.outcomes.select { |outcome| outcome.deletion == 20 }

    expect(same_product.length).to eq(1)
    expect(same_product.first.homology.length).to eq(8)
  end

  it "scores a short deletion above a long one with the same repeat" do
    short = described_class.microhomology_score("AGG", 4)
    long = described_class.microhomology_score("AGG", 40)

    expect(short).to be > long
  end

  it "weights a GC-rich repeat above an AT-rich one of the same length" do
    expect(described_class.microhomology_score("GGCC", 10))
      .to be > described_class.microhomology_score("AATT", 10)
  end

  it "marks an outcome as a frameshift when the length change is not a multiple of three" do
    outcomes = described_class.predict(sequence, cut_site: 41, top: 100).outcomes

    outcomes.each do |outcome|
      expect(outcome.frameshift?).to eq((outcome.length_change % 3) != 0)
    end
    expect(outcomes.find { |outcome| outcome.kind == :insertion }.insertion.length).to eq(1)
  end

  it "answers for a guide and reports the same thing as for its cut site" do
    guide = RbBioLab::Design::GuideFinder.new.candidates(sequence).first
    expect(described_class.for_guide(guide, sequence).to_h)
      .to eq(described_class.predict(sequence, cut_site: guide.cut_site).to_h)
  end

  it "refuses a cut site outside the sequence" do
    expect { described_class.predict(sequence, cut_site: 10**6) }
      .to raise_error(RbBioLab::SequenceError, /outside/)
  end

  describe "the model registry" do
    after do
      models = described_class::Models
      models.unregister(:spec_repair) if models.registered?(:spec_repair)
    end

    it "registers the built-in model under its own name" do
      expect(described_class::Models.names).to eq([:microhomology])
      expect(described_class.predict(sequence, cut_site: 41, model: :microhomology).to_h)
        .to eq(described_class.predict(sequence, cut_site: 41).to_h)
    end

    it "uses a registered model and works out the frequencies from its scores" do
      described_class::Models.register(:spec_repair, version: "spec-1") do |_sequence, cut|
        [described_class::Outcome.new(kind: :deletion, deletion: 3, insertion: "", homology: "AA",
                                      start: cut - 3, stop: cut, score: 3.0),
         described_class::Outcome.new(kind: :deletion, deletion: 1, insertion: "", homology: "A",
                                      start: cut - 1, stop: cut, score: 1.0)]
      end
      prediction = described_class.predict(sequence, cut_site: 41, model: :spec_repair)

      expect(prediction.outcomes.map(&:deletion)).to eq([3, 1])
      expect(prediction.outcomes.first.frequency).to be_within(1e-9).of(0.75)
      expect(prediction.frameshift_probability).to be_within(1e-9).of(0.25)
    end

    it "refuses a model that answers with something other than outcomes" do
      described_class::Models.register(:spec_repair, version: "spec-1") { ["an allele"] }

      expect { described_class.predict(sequence, cut_site: 41, model: :spec_repair) }
        .to raise_error(RbBioLab::Error, /not an Outcome/)
    end

    it "refuses to remove the built-in model or to use an unknown one" do
      expect { described_class::Models.unregister(:microhomology) }
        .to raise_error(RbBioLab::Error, /built-in/)
      expect { described_class.predict(sequence, cut_site: 41, model: :nope) }
        .to raise_error(RbBioLab::UnknownComponentError, /nope/)
    end
  end

  it "says so when there is no microhomology to go on" do
    flat = RbBioLab::Sequence.new(("A" * 30) + ("G" * 30))
    prediction = described_class.predict(flat, cut_site: 30)

    expect(prediction.notes.first).to include("not predictable from the sequence alone")
      .or include("most likely product")
  end
end

RSpec.describe RbBioLab::Design::Modulator do
  let(:sequence) { RbBioLab::IO::Fasta.read(File.join(EXAMPLES, "HBB_exon1.fa")).first }

  it "registers activators, repressors and chromatin writers" do
    expect(described_class.for_mode(:activation).map(&:name)).to include(:VPR, :SAM)
    expect(described_class.for_mode(:interference).map(&:name)).to include(:KRAB)
    expect(described_class[:DNMT3A]).not_to be_reversible
    expect(described_class[:KRAB]).to be_reversible
  end

  it "places an activator upstream of the TSS and a repressor over it" do
    activating = described_class.plan(sequence, tss: 150, effector: :VPR)
    repressing = described_class.plan(sequence, tss: 150, effector: :KRAB)

    expect(activating.map(&:distance_to_tss)).to all(be_negative)
    expect(repressing.map(&:distance_to_tss)).to all(be >= described_class[:KRAB].window.first)
    expect(repressing.map(&:distance_to_tss)).to all(be <= described_class[:KRAB].window.last)
  end

  it "measures the distance along the gene's own direction of transcription" do
    forward = described_class.plan(sequence, tss: 150, effector: :VPR, orientation: :plus).first
    reverse = described_class.plan(sequence, tss: 150, effector: :VPR, orientation: :minus).first

    expect(forward.guide.start).to be < 150
    expect(reverse.guide.start).to be > 150
    expect(reverse.distance_to_tss).to be_negative
  end

  it "keeps out-of-window guides when asked, and scores them far lower" do
    inside = described_class.plan(sequence, tss: 150, effector: :KRAB).first
    everything = described_class.plan(sequence, tss: 150, effector: :KRAB, window_only: false)
    outside = everything.reject(&:in_window?)

    expect(outside).not_to be_empty
    expect(outside.map(&:score).max).to be < inside.score
    expect(outside.first.notes.join(" ")).to include("expect no effect")
  end

  it "spreads a tiling panel out instead of clustering it on one spot" do
    panel = described_class.tiling_panel(sequence, tss: 150, effector: :KRAB, size: 4, spacing: 25)
    distances = panel.map(&:distance_to_tss).sort

    expect(panel.length).to eq(4)
    distances.each_cons(2) { |a, b| expect(b - a).to be >= 25 }
  end

  it "refuses a TSS outside the sequence and an effector it does not know" do
    expect { described_class.plan(sequence, tss: 10**6, effector: :KRAB) }
      .to raise_error(RbBioLab::SequenceError, /outside/)
    expect { described_class.plan(sequence, tss: 150, effector: :MAGIC) }
      .to raise_error(RbBioLab::UnknownComponentError, /MAGIC/)
  end
end

RSpec.describe RbBioLab::Design::Integrase do
  let(:sequence) { RbBioLab::IO::Fasta.read(File.join(EXAMPLES, "HBB_exon1.fa")).first }

  it "describes the two-step protocol with the pegRNA that writes the landing site" do
    plan = described_class.plan(sequence, position: 60, cargo_length: 4_000)

    expect(plan.steps.map(&:order)).to eq([1, 2, 3])
    expect(plan.steps.first.description).to include("attB")
    att_b = described_class[:Bxb1].att_b
    # The template is written in the orientation of the strand the pegRNA
    # primes from, so either reading of the site is correct here.
    expect(plan.steps.first.pegrna.rt_template)
      .to include(att_b).or include(RbBioLab::Sequence.new(att_b).reverse_complement.to_s)
    expect(plan.steps.last.description).to include("attL")
  end

  it "warns when the cargo is larger than the system is characterised for" do
    plan = described_class.plan(sequence, position: 60, cargo_length: 60_000)

    expect(plan.warnings.join(" ")).to include("past the 36000 bp")
  end

  it "warns that PhiC31 is not orthogonal" do
    plan = described_class.plan(sequence, position: 60, cargo_length: 4_000, system: :PhiC31)

    expect(plan.warnings.join(" ")).to include("not orthogonal")
  end

  it "finds a planted attP pseudo-site and reports where the cassette could land" do
    attp = described_class[:Bxb1].att_p
    planted = RbBioLab::Sequence.new(("ACGT" * 20) + attp + ("TGCA" * 20))
    sites = described_class.pseudo_sites(planted, :Bxb1)

    expect(sites.map(&:position)).to include(80)
    expect(sites.find { |site| site.position == 80 }.identity).to eq(1.0)
    plan = described_class.plan(planted, position: 20, cargo_length: 1_000)
    expect(plan).not_to be_unique_landing
    expect(plan.warnings.join(" ")).to include("pseudo-site")
  end

  it "says so when no pegRNA can write the landing site" do
    short = RbBioLab::Sequence.new("ACGT" * 10)
    plan = described_class.plan(short, position: 39, cargo_length: 1_000)

    expect(plan.steps.first.pegrna).to be_nil
    expect(plan.warnings.join(" ")).to include("no pegRNA")
  end

  it "refuses a position outside the sequence and a system it does not know" do
    expect { described_class.plan(sequence, position: 10**6, cargo_length: 100) }
      .to raise_error(RbBioLab::SequenceError, /outside/)
    expect { described_class[:Int9] }.to raise_error(RbBioLab::UnknownComponentError, /Int9/)
  end
end

RSpec.describe RbBioLab::Design::Scoring::Models do
  let(:guide) do
    RbBioLab::Design::GuideFinder.new.candidates(
      RbBioLab::IO::Fasta.read(File.join(EXAMPLES, "HBB_exon1.fa")).first
    ).first
  end

  after { described_class.unregister(:spec_model) if described_class.registered?(:spec_model) }

  it "ships the built-in models with their versions" do
    expect(described_class.names).to include(:heuristic, :position_weighted)
    expect(described_class[:heuristic].version).to eq(RbBioLab::Design::Scoring::MODEL_VERSION)
  end

  it "scores through a registered plug-in" do
    described_class.register(:spec_model, version: "spec-1", &:gc_content)

    expect(RbBioLab::Design::Scoring.on_target(guide, model: :spec_model))
      .to be_within(1e-9).of(guide.gc_content)
  end

  it "clamps a model that answers outside 0..1 and rejects one that answers nonsense" do
    described_class.register(:spec_model, version: "spec-1") { 7.5 }
    expect(RbBioLab::Design::Scoring.on_target(guide, model: :spec_model)).to eq(1.0)

    described_class.register(:spec_model, version: "spec-1") { "not a score" }
    expect { RbBioLab::Design::Scoring.on_target(guide, model: :spec_model) }
      .to raise_error(RbBioLab::Error, /not a score/)
  end

  it "refuses to remove a built-in model or to use an unknown one" do
    expect { described_class.unregister(:heuristic) }.to raise_error(RbBioLab::Error, /built-in/)
    expect { RbBioLab::Design::Scoring.on_target(guide, model: :nope) }
      .to raise_error(RbBioLab::UnknownComponentError, /nope/)
  end

  it "uses a supplied CFD matrix in place of the built-in approximation" do
    spacer = guide.spacer.to_s
    other = spacer[0] == "A" ? "C" : "A"
    site = other + spacer[1..]
    matrix = { [0, spacer[0], other] => 0.25 }

    expect(RbBioLab::Design::Scoring.cfd(guide, site, matrix: matrix)).to be_within(1e-9).of(0.25)
    expect(RbBioLab::Design::Scoring.cfd(guide, site)).not_to be_within(0.01).of(0.25)
  end
end
