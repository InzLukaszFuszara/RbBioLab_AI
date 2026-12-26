# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require "spec_helper"

RSpec.describe RbBioLab::Design::Mechanism do
  describe ".classify" do
    it "calls a recessive truncating variant a loss of function with high confidence" do
      finding = described_class.classify(gene: "CFTR", consequence: :nonsense,
                                         inheritance: :recessive, zygosity: :homozygous)

      expect(finding.mechanism).to eq(:loss_of_function)
      expect(finding.confidence).to eq(:high)
      expect(finding).to be_loss_of_function
      expect(finding.rationale.first).to include("CFTR carries a premature stop codon")
    end

    it "calls a dominant truncating variant in the last exon a dominant negative" do
      finding = described_class.classify(gene: "COL1A1", consequence: :frameshift,
                                         inheritance: :dominant, last_exon: true)

      expect(finding.mechanism).to eq(:dominant_negative)
      expect(finding.rationale.last).to include("escapes nonsense-mediated decay")
    end

    it "calls a dominant truncating variant elsewhere haploinsufficiency" do
      finding = described_class.classify(gene: "NF1", consequence: :nonsense, inheritance: :dominant)

      expect(finding.mechanism).to eq(:loss_of_function)
      expect(finding.rationale.last).to include("haploinsufficiency")
    end

    it "treats a dominant repeat expansion as a toxic gain of function" do
      finding = described_class.classify(gene: "HTT", consequence: :repeat_expansion,
                                         inheritance: :dominant)

      expect(finding.mechanism).to eq(:gain_of_function)
      expect(finding.confidence).to eq(:high)
    end

    it "refuses to guess for a dominant missense variant and says what to do instead" do
      finding = described_class.classify(gene: "SOD1", consequence: :missense, inheritance: :dominant)

      expect(finding).to be_uncertain
      expect(finding.confidence).to eq(:low)
      expect(finding.next_steps.first).to include("functional assay")
    end

    it "lets supplied functional evidence outrank the heuristics" do
      finding = described_class.classify(gene: "SOD1", consequence: :missense, inheritance: :dominant,
                                         evidence: [:toxic_gain])

      expect(finding.mechanism).to eq(:gain_of_function)
      expect(finding.confidence).to eq(:high)
      expect(finding.rationale.first).to include("Functional evidence for toxic gain")
    end

    it "classifies every consequence it declares" do
      described_class::CONSEQUENCES.each_key do |consequence|
        finding = described_class.classify(gene: "GENE", consequence: consequence,
                                           inheritance: :dominant)
        expect(described_class::MECHANISMS).to include(finding.mechanism)
      end
    end

    it "rejects a consequence it does not model" do
      expect { described_class.classify(gene: "GENE", consequence: :teleportation) }
        .to raise_error(RbBioLab::UnknownComponentError, /teleportation/)
    end
  end

  describe ".phrase" do
    it "puts the right article in front of the description" do
      expect(described_class.phrase(:missense)).to eq("an amino-acid substitution")
      expect(described_class.phrase(:frameshift)).to eq("a frameshift")
    end
  end
end

RSpec.describe RbBioLab::Design::Target do
  describe ".context" do
    it "describes an ex vivo stem cell population" do
      context = described_class.context(:hspc)

      expect(context.mode).to eq(:ex_vivo)
      expect(context).to be_hdr_competent
      expect(context).to be_dividing
      expect(context.required_edit_fraction).to be_within(0.001).of(0.2)
    end

    it "describes a post-mitotic in vivo population as HDR-incompetent" do
      context = described_class.context(:cns_neuron)

      expect(context).not_to be_hdr_competent
      expect(context).not_to be_dividing
      expect(context.delivery).to include(:aav9)
    end

    it "refuses a germline context through the safety gate" do
      expect { described_class.context(:zygote) }
        .to raise_error(RbBioLab::SafetyRefusal, /germline/)
    end

    it "reports a cell type it does not model as unknown" do
      expect { described_class.context(:pancreas) }
        .to raise_error(RbBioLab::UnknownComponentError, /pancreas/)
    end
  end

  describe ".somatic_sufficiency" do
    it "accepts an ex vivo population where the edit can be selected for" do
      finding = described_class.somatic_sufficiency(described_class.context(:hspc))

      expect(finding[:sufficient]).to be(true)
      expect(finding[:rationale]).to include("edited outside the body")
    end

    it "leaves a non-cell-autonomous product as an open question" do
      finding = described_class.somatic_sufficiency(described_class.context(:cns_neuron),
                                                    cell_autonomous: false)

      expect(finding[:sufficient]).to be(false)
      expect(finding[:rationale]).to include("not cell-autonomous")
    end
  end
end

RSpec.describe RbBioLab::Design::Strategy do
  let(:sickle_cell) do
    described_class.plan(gene: "HBB", consequence: :missense, inheritance: :recessive,
                         zygosity: :homozygous, cell_type: :hspc)
  end

  it "recommends point correction for a correctable loss of function" do
    expect(sickle_cell.mechanism.mechanism).to eq(:loss_of_function)
    expect(sickle_cell.recommended.id).to eq(:point_correction)
    expect(sickle_cell.recommended.score).to be > 80
    expect(sickle_cell.strategies.map(&:id)).not_to include(:knockout)
  end

  it "ranks silencing above cutting for a toxic allele in post-mitotic cells" do
    plan = described_class.plan(gene: "HTT", consequence: :repeat_expansion, inheritance: :dominant,
                                zygosity: :heterozygous, cell_type: :cns_neuron)

    expect(plan.mechanism.mechanism).to eq(:gain_of_function)
    expect(plan.recommended.id).to eq(:silencing)
    expect(plan.strategies.map(&:id)).to include(:allele_specific_knockout)
    expect(plan.somatic[:sufficient]).to be(false)
  end

  it "drops homology-directed repair from the chemistries of a post-mitotic target" do
    plan = described_class.plan(gene: "PCSK9", consequence: :nonsense, inheritance: :dominant,
                                cell_type: :hepatocyte)
    addition = plan.strategies.find { |candidate| candidate.id == :gene_addition }

    expect(addition.modalities).not_to include(:hdr)
    expect(plan.strategies.find { |c| c.id == :point_correction }.modalities).not_to include(:hdr)
  end

  it "cautions when an allele-specific plan has no difference to aim at" do
    plan = described_class.plan(gene: "HTT", consequence: :repeat_expansion, inheritance: :dominant,
                                zygosity: :homozygous, cell_type: :cns_neuron)
    allele_specific = plan.strategies.find { |candidate| candidate.id == :allele_specific_knockout }

    expect(allele_specific.cautions.first).to include("heterozygous difference")
    expect(allele_specific).not_to be_unreserved
  end

  it "cautions that a frameshift cannot be undone by changing one base" do
    plan = described_class.plan(gene: "DMD", consequence: :frameshift, inheritance: :x_linked,
                                cell_type: :skeletal_muscle)
    correction = plan.strategies.find { |candidate| candidate.id == :point_correction }

    expect(correction.cautions.join(" ")).to include("not corrected by changing a single base")
    expect(plan.strategies.first.id).to eq(:exon_skipping)
  end

  it "plans for both mechanisms while the mechanism is uncertain" do
    plan = described_class.plan(gene: "SOD1", consequence: :missense, inheritance: :dominant,
                                zygosity: :heterozygous, cell_type: :cns_neuron)

    expect(plan.mechanism).to be_uncertain
    expect(plan.strategies.map(&:id)).to include(:point_correction, :silencing)
    expect(plan.strategies).to all(satisfy { |c| c.cautions.any? { |x| x.include?("uncertain") } })
  end

  it "refuses a germline target before it produces any strategy" do
    expect do
      described_class.plan(gene: "HBB", consequence: :missense, cell_type: :embryo)
    end.to raise_error(RbBioLab::SafetyRefusal)
  end

  it "carries the safety verdict and flags a gene that needs oversight" do
    plan = described_class.plan(gene: "PCSK9", consequence: :nonsense, inheritance: :dominant,
                                cell_type: :hepatocyte)

    expect(plan.verdict.status).to eq(:flagged)
    expect(plan.verdict.flags.join(" ")).to include("oversight required")
  end

  it "serialises a whole plan for the project record" do
    hash = sickle_cell.to_h

    expect(hash[:gene]).to eq("HBB")
    expect(hash[:mechanism][:mechanism]).to eq(:loss_of_function)
    expect(hash[:target][:id]).to eq(:hspc)
    expect(hash[:strategies].first[:id]).to eq(:point_correction)
    expect(hash[:safety][:statement]).to eq(RbBioLab::RESEARCH_USE_ONLY)
    expect(hash[:model_version]).to eq(RbBioLab::Design::Scoring::MODEL_VERSION)
  end

  it "is reachable from the top-level API" do
    plan = RbBioLab.plan_strategy(gene: "HBB", consequence: :missense, inheritance: :recessive,
                                  cell_type: :hspc)

    expect(plan.recommended.label).to eq("Point correction")
  end
end

RSpec.describe RbBioLab::Gui::Wizard do
  let(:plan) do
    RbBioLab.plan_strategy(gene: "HBB", consequence: :missense, inheritance: :recessive,
                           cell_type: :hspc)
  end

  it "declares its steps in the order the decisions are made" do
    expect(described_class.step_ids.first(3)).to eq(%i[target mechanism strategy])
    expect(described_class.available.map { |step| step[:id] })
      .to eq(%i[target mechanism strategy editor])
  end

  it "rejects a step it does not declare" do
    expect { described_class.step(:crystallography) }
      .to raise_error(RbBioLab::UnknownComponentError, /crystallography/)
  end

  it "builds a rationale that names the mechanism, the target and what is open" do
    lines = described_class.rationale(plan)

    expect(lines.first).to include("Mechanism: loss of function")
    expect(lines.join(" ")).to include("Haematopoietic stem and progenitor cell")
    expect(lines.join(" ")).to include("Recommended: Point correction")
  end

  it "lays the strategies out as table rows, best first" do
    rows = described_class.strategy_rows(plan)

    expect(rows.first[0]).to eq("Point correction")
    expect(rows.first[2]).to include("base editing")
    expect(rows.map { |row| row[1] }).to eq(rows.map { |row| row[1] }.sort.reverse)
  end
end
