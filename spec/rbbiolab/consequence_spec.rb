# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require "spec_helper"

RSpec.describe "what an edit leaves behind" do
  describe RbBioLab::Consequence::Protein do
    let(:cds) { "ATG#{"AAG" * 100}TAA" }

    it "translates the allele and finds its stop" do
      outcome = described_class.assess(cds, junctions: [60])
      expect(outcome.residues).to eq(101)
      expect(outcome.stop_codon).to eq("TAA")
    end

    it "predicts decay for a stop well upstream of the last junction" do
      allele = "ATG#{"AAG" * 100}TAA#{"AAG" * 100}"
      outcome = described_class.assess(allele, junctions: [200, 600])
      expect(outcome.decay).to eq(:predicted)
      expect(outcome.reason).to include("beyond the 55 nucleotide boundary")
    end

    it "lets a stop in the last exon escape" do
      outcome = described_class.assess(cds, junctions: [60])
      expect(outcome.decay).to eq(:escaped)
      expect(outcome.reason).to include("last exon")
    end

    it "lets a stop inside the 55 nucleotide window escape" do
      allele = "ATG#{"AAG" * 30}TAA#{"AAG" * 10}"
      outcome = described_class.assess(allele, junctions: [120])
      expect(outcome.decay).to eq(:escaped)
      expect(outcome.reason).to include("inside the window")
    end

    it "names the intronless escape rather than applying the rule anyway" do
      allele = "ATG#{"AAG" * 100}TAA#{"AAG" * 100}"
      outcome = described_class.assess(allele, junctions: [200, 600], intronless: true)
      expect(outcome.decay).to eq(:escaped)
      expect(outcome.reason).to include("no exon–exon junction")
    end

    it "answers unknown rather than guessing when no junction is given" do
      expect(described_class.assess(cds).decay).to eq(:unknown)
      expect(described_class.assess(cds).reason).to include("supply them")
    end

    it "says decay is a rule and not a measurement, on every answer" do
      expect(described_class.assess(cds, junctions: [60]).notes)
        .to include(described_class::DECAY_IS_A_RULE)
    end

    it "says a truncation is not an absence wherever a protein is still made" do
      expect(described_class.assess(cds, junctions: [60]).notes)
        .to include(described_class::TRUNCATION_IS_NOT_ABSENCE)
    end

    it "reports a shifted reading frame" do
      expect(described_class.assess("#{cds}A", junctions: [60])).to be_frameshift
    end

    it "refuses an empty allele" do
      expect { described_class.assess("") }
        .to raise_error(RbBioLab::ValidationError, /needs a coding sequence/)
    end

    it "compares the reference with the edited allele" do
      edited = "ATG#{"AAG" * 20}TAA"
      comparison = described_class.compare(cds, edited, junctions: [60])
      expect(comparison[:residues_lost]).to eq(80)
      expect(comparison[:shared]).to eq(21)
    end
  end

  describe RbBioLab::Consequence::Truncation do
    let(:domains) do
      [{ name: "coiled-coil", role: :oligomerisation, from: 10, to: 120 },
       { name: "DNA-binding", role: :binding, from: 150, to: 300 },
       { name: "kinase", role: :catalytic, from: 500, to: 780 }]
    end

    it "says which domains survive the product" do
      report = described_class.assess(400, domains: domains)
      expect(report.kept.map(&:name)).to contain_exactly("coiled-coil", "DNA-binding")
      expect(report.lost.map(&:name)).to eq(["kinase"])
    end

    it "names a dominant-negative when binding survives and catalysis does not" do
      report = described_class.assess(400, domains: domains)
      expect(report).to be_dominant_negative
      expect(report.warnings.join(" ")).to include("a good knockout score may be the wrong answer")
    end

    it "does not name one when the product keeps nothing" do
      expect(described_class.assess(5, domains: domains)).not_to be_dominant_negative
    end

    it "reports a domain cut through as neither kept nor lost" do
      report = described_class.assess(200, domains: domains)
      expect(report.partial.map(&:name)).to eq(["DNA-binding"])
      expect(report.warnings.join(" ")).to include("cut through")
    end

    it "says interference is measured rather than scoring the risk" do
      report = described_class.assess(400, domains: domains)
      expect(report.warnings).to include(described_class::INTERFERENCE_IS_MEASURED)
      expect(report.to_h).not_to have_key(:probability)
    end

    it "names an unknown domain role rather than guessing" do
      expect { described_class.assess(100, domains: [{ name: "x", role: :magic, from: 1, to: 2 }]) }
        .to raise_error(RbBioLab::UnknownComponentError, /unknown domain role/)
    end
  end

  describe RbBioLab::Consequence::Bystander do
    let(:cds) { "ATGGAAGAGTGCAAATAA" }

    it "classifies each edit as synonymous, missense or nonsense" do
      report = described_class.classify(cds, edits: [{ position: 5, to: "G" }], intended: [5])
      expect(report.changes.first.kind).to eq(:missense)
      expect(report.changes.first.label).to include("p.E2G")
    end

    it "separates the intended edit from the bystanders" do
      report = described_class.classify(cds, edits: [{ position: 5, to: "G" },
                                                     { position: 11, to: "A" }], intended: [5])
      expect(report.bystanders.map(&:position)).to eq([11])
    end

    it "treats a bystander stop as a reason to reject the design" do
      report = described_class.classify("ATGCAACGGTAA", edits: [{ position: 4, to: "T" }])
      expect(report.changes.first.kind).to eq(:nonsense)
      expect(report.rejecting).not_to be_empty
    end

    it "catches a start codon lost" do
      report = described_class.classify(cds, edits: [{ position: 1, to: "G" }])
      expect(report.changes.first.kind).to eq(:start_lost)
    end

    it "catches a stop codon read through" do
      report = described_class.classify(cds, edits: [{ position: 16, to: "C" }])
      expect(report.changes.first.kind).to eq(:stop_lost)
    end

    it "says a silent bystander still changes the sequence" do
      report = described_class.classify("ATGCTGTAA", edits: [{ position: 6, to: "A" }])
      expect(report.changes.first.kind).to eq(:synonymous)
      expect(report.notes.join(" ")).to include("still change the sequence")
    end

    it "says a window is not a rate" do
      expect(described_class.classify(cds, edits: [{ position: 5, to: "G" }]).notes)
        .to include(described_class::WINDOW_IS_NOT_A_RATE)
    end

    it "refuses an edit outside the sequence" do
      expect { described_class.classify(cds, edits: [{ position: 500, to: "G" }]) }
        .to raise_error(RbBioLab::ValidationError, /outside the sequence/)
    end
  end

  describe RbBioLab::Consequence::Regulatory do
    let(:region) { "#{"CG" * 200}CCACCAGGGGGCAC#{"AT" * 200}" }

    it "finds the CpG island the edit falls in" do
      report = described_class.assess(region, chromosome: "chr7", start: 1_000, stop: 1_500)
      expect(report.of_kind(:cpg_island)).not_to be_empty
    end

    it "finds a CTCF consensus and calls it a place to look" do
      report = described_class.assess(region, chromosome: "chr7", start: 1_000, stop: 1_500)
      expect(report.of_kind(:ctcf)).not_to be_empty
      expect(report.warnings).to include(described_class::MOTIF_IS_A_PLACE_TO_LOOK)
    end

    it "raises a hard warning at an imprinted locus and names the parental allele" do
      report = described_class.assess(region, chromosome: "chr11", start: 1_999_500,
                                              stop: 2_000_500)
      expect(report).to be_imprinted
      expect(report.warnings.join(" ")).to include("paternal allele carries the mark")
      expect(report.advice.join(" ")).to include("Phase the alleles")
    end

    it "does not raise it away from one" do
      expect(described_class.assess(region, chromosome: "chr11", start: 50_000_000,
                                            stop: 50_000_500)).not_to be_imprinted
    end

    it "says when an annotated element lies wholly inside the edit" do
      report = described_class.assess(region, chromosome: "chr7", start: 1_000, stop: 2_000,
                                              elements: [{ kind: "enhancer", start: 1_200,
                                                           stop: 1_300 }])
      expect(report.of_kind(:element).first.overlap).to eq(:removed)
      expect(report.warnings.join(" ")).to include("lie wholly inside the edit")
    end

    it "refuses a region with no sequence" do
      expect { described_class.assess("", chromosome: "chr7", start: 1, stop: 2) }
        .to raise_error(RbBioLab::ValidationError, /needs its sequence/)
    end
  end

  describe RbBioLab::Consequence::Position do
    it "gives no probability of silencing, and says why" do
      report = described_class.assess(site: :aavs1, promoter: :EF1a)
      expect(report.risks).to include(described_class::NO_SILENCING_PROBABILITY)
      expect(report.to_h).not_to have_key(:probability)
    end

    it "says which promoters were observed to silence in vivo" do
      expect(described_class.assess(site: :aavs1, promoter: :CAG).risks.join(" "))
        .to include("reported to silence in vivo")
      expect(described_class.assess(site: :aavs1, promoter: :EF1a).risks.join(" "))
        .not_to include("reported to silence in vivo")
    end

    it "counts the cassette's own CpG density rather than assuming it" do
      report = described_class.assess(site: :aavs1, promoter: :EF1a, cassette: "CG" * 500)
      expect(report.cpg_per_kb).to eq(500.0)
      expect(report.risks.join(" ")).to include("methylation substrate")
    end

    it "names the protective elements that were included" do
      report = described_class.assess(site: :aavs1, promoter: :EF1a, protections: [:cHS4])
      expect(report.protections.first[:label]).to include("HS4")
    end

    it "asks for expression per cell rather than a pool average" do
      expect(described_class.assess(site: :random, promoter: :PGK).advice.join(" "))
        .to include("per cell over time")
    end

    it "names an unknown site rather than guessing" do
      expect { described_class.assess(site: :somewhere, promoter: :EF1a) }
        .to raise_error(RbBioLab::UnknownComponentError, /unknown site/)
    end
  end

  describe RbBioLab::Consequence::Alleles do
    let(:sequence) do
      srand(11)
      RbBioLab::Sequence.new("ATG#{Array.new(600) { %w[A C G T].sample }.join}TAA")
    end
    let(:prediction) { RbBioLab::Design::RepairOutcome.predict(sequence, cut_site: 300, top: 5) }
    let(:ranked) do
      described_class.rank(prediction, cds: sequence.to_s, cut_in_cds: 300,
                                       junctions: [100, 500])
    end

    it "shows both rankings rather than choosing one" do
      expect(ranked[:by_frequency].length).to eq(ranked[:by_consequence].length)
      expect(ranked[:notes]).to include(described_class::TWO_RANKINGS)
    end

    it "classifies each allele by what it leaves behind" do
      expect(ranked[:by_consequence].map { |allele| allele[:classification] })
        .to all(satisfy { |kind| described_class.classes.include?(kind) })
    end

    it "puts a clean null ahead of a truncation in the consequence ranking" do
      ordered = ranked[:by_consequence].map { |allele| allele[:classification] }
      expect(ordered.map { |kind| described_class.classes.index(kind) })
        .to eq(ordered.map { |kind| described_class.classes.index(kind) }.sort)
    end

    it "says when the most frequent allele is not the best one" do
      best = ranked[:by_consequence].first
      most = ranked[:by_frequency].first
      if best[:label] == most[:label]
        expect(ranked[:notes].length).to be >= 1
      else
        expect(ranked[:notes].join(" ")).to include("is not the one that leaves the cleanest")
      end
    end

    it "names the alleles that leave a dominant-negative product" do
      with_domains = described_class.rank(
        prediction, cds: sequence.to_s, cut_in_cds: 300, junctions: [100, 500],
                    domains: [{ name: "cc", role: :oligomerisation, from: 5, to: 40 },
                              { name: "kin", role: :catalytic, from: 120, to: 190 }]
      )
      poisoning = with_domains[:by_consequence].select { |allele| allele[:dominant_negative] }
      expect(with_domains[:notes].join(" ")).to include("dominant-negative needs") unless
        poisoning.empty?
      expect(poisoning.map { |allele| allele[:classification] }).to all(eq(:truncated))
    end

    it "refuses a ranking with no coding sequence" do
      expect { described_class.rank(prediction, cds: "", cut_in_cds: 300) }
        .to raise_error(RbBioLab::ValidationError, /needs the coding sequence/)
    end
  end
end
