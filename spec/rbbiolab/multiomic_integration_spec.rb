# frozen_string_literal: true

require "rbbiolab"

RSpec.describe "multi-omic integration" do
  let(:chain) { RbBioLab::Integration::Chain }
  let(:disagreement) { RbBioLab::Integration::Disagreement }
  let(:allelic) { RbBioLab::Integration::Allelic }
  let(:verification) { RbBioLab::Integration::Verification }
  let(:threshold) { RbBioLab::Integration::Threshold }

  describe RbBioLab::Integration::Chain do
    it "runs from the intervention to the phenotype, in that order" do
      expect(chain.names)
        .to eq(%i[intervention chromatin methylation transcript protein phenotype])
    end

    it "refuses a chain with no cell type, by name" do
      expect { chain.build({ protein: 1.0 }, cell_type: "") }
        .to raise_error(RbBioLab::ValidationError, /cell type/)
    end

    it "names the levels nobody measured" do
      built = chain.build({ protein: 0.4 }, cell_type: "HEK293")
      expect(built[:missing]).to include(:transcript, :phenotype)
    end

    it "fills in no level from the one above it" do
      built = chain.build({ transcript: 0.2 }, cell_type: "HEK293")
      protein = built[:levels].find { |level| level[:name] == :protein }
      expect(protein[:measured]).to be_nil
      expect(protein[:direction]).to eq("not measured")
    end

    it "says an arrow is the order of comparison and not a mechanism" do
      expect(chain.build({ protein: 0.4 }, cell_type: "HEK293")[:notes].join(" "))
        .to include("not a demonstrated mechanism")
    end

    it "describes a direction in words rather than as a fold-change" do
      built = chain.build({ protein: 0.4 }, cell_type: "HEK293")
      expect(built[:levels].find { |level| level[:name] == :protein }[:direction])
        .to eq("lower than the control")
    end

    it "says one level is a measurement and not a chain" do
      expect(chain.build({ protein: 0.4 }, cell_type: "HEK293")[:notes].join(" "))
        .to include("not a chain")
    end

    it "refuses a level it does not have" do
      expect { chain.build({ vibes: 1.0 }, cell_type: "HEK293") }
        .to raise_error(RbBioLab::UnknownComponentError, /transcript/)
    end

    it "refuses a measurement that is not a number" do
      expect { chain.build({ protein: "lots" }, cell_type: "HEK293") }
        .to raise_error(RbBioLab::ValidationError, /relative to the control/)
    end
  end

  describe RbBioLab::Integration::Disagreement do
    def find(measurements)
      disagreement.find(measurements, cell_type: "HEK293")
    end

    it "finds an edit with no protein change and names the three explanations" do
      finding = find(intervention: 0.8, protein: 1.0)[:findings]
                .find { |entry| entry[:name] == :edited_but_no_protein }
      expect(finding[:points_at]).to include("escapes decay")
      expect(finding[:points_at]).to include("peptides do not cover")
    end

    it "sends the user to the peptide coverage first, as the cheapest check" do
      finding = find(intervention: 0.8, protein: 1.0)[:findings]
                .find { |entry| entry[:name] == :edited_but_no_protein }
      expect(finding[:settled_by]).to include("cheapest")
    end

    it "reads a fallen transcript with a steady protein as a half-life question" do
      finding = find(transcript: 0.3, protein: 0.95)[:findings]
                .find { |entry| entry[:name] == :transcript_but_no_protein }
      expect(finding[:points_at]).to include("half-life")
    end

    it "sends a closed locus with steady protein to the transcript in between" do
      finding = find(chromatin: 0.3, protein: 1.0)[:findings]
                .find { |entry| entry[:name] == :repressed_but_no_protein }
      expect(finding[:settled_by]).to include("measure the transcript")
    end

    it "reads a fallen protein with a steady phenotype as a threshold question" do
      finding = find(protein: 0.3, phenotype: 1.0)[:findings]
                .find { |entry| entry[:name] == :protein_but_no_phenotype }
      expect(finding[:points_at]).to include("threshold")
    end

    it "sends methylation up with accessibility unchanged to a per-read assay" do
      finding = find(methylation: 1.6, chromatin: 1.0)[:findings]
                .find { |entry| entry[:name] == :methylated_but_open }
      expect(finding[:settled_by]).to include("per-read methylation")
    end

    it "names a missing methylation measurement as a gap rather than a result" do
      finding = find(chromatin: 0.4)[:findings]
                .find { |entry| entry[:name] == :chromatin_without_methylation }
      expect(finding[:points_at]).to include("gap rather than a disagreement")
    end

    it "names a chain that jumps from the edit to the protein" do
      finding = find(intervention: 0.8, protein: 0.4)[:findings]
                .find { |entry| entry[:name] == :protein_without_transcript }
      expect(finding[:settled_by]).to include("transcript level")
    end

    it "finds nothing where the levels move together" do
      answer = find(transcript: 0.3, protein: 0.3)
      expect(answer[:findings]).to be_empty
      expect(answer[:agreeing]).to be(true)
    end

    it "says agreement is consistent with the chain and not a demonstration of it" do
      expect(find(transcript: 0.3, protein: 0.3)[:notes].join(" "))
        .to include("not a demonstration of it")
    end

    it "never decides which of two measurements is wrong" do
      expect(find(transcript: 0.3, protein: 0.95)[:notes].join(" "))
        .to include("Nothing here decides which measurement to believe")
    end

    it "says its threshold is the application's own and not a statistical test" do
      expect(find(protein: 0.3, phenotype: 1.0)[:notes].join(" "))
        .to include("not a statistical test")
    end

    it "says a disagreement is a finding rather than a mistake" do
      expect(find(transcript: 0.3, protein: 0.95)[:notes].join(" "))
        .to include("not a mistake")
    end
  end

  describe RbBioLab::Integration::Allelic do
    it "says on every answer that phasing comes first" do
      expect(allelic.assess(edited: 1, other: 1)[:notes].join(" "))
        .to include("phasing result before it is an expression result")
    end

    it "makes no per-allele claim where the reads were not phased" do
      answer = allelic.assess(edited: 1, other: 4)
      expect(answer[:claims].first[:statement]).to include("was not established")
    end

    it "makes the claim once the reads are phased" do
      answer = allelic.assess(edited: 1, other: 4, phased: true)
      expect(answer[:claims].first[:statement]).to include("20 %")
    end

    it "warns that mapping bias looks the same as allele-specific expression" do
      expect(allelic.assess(edited: 1, other: 4)[:notes].join(" "))
        .to include("result about the aligner")
    end

    it "says an even split is also what a silenced-and-compensated locus looks like" do
      expect(allelic.assess(edited: 1, other: 1, phased: true)[:notes].join(" "))
        .to include("compensates")
    end

    it "warns about imprinting when the reading is methylation" do
      expect(allelic.assess(edited: 1, other: 4, kind: :methylation)[:notes].join(" "))
        .to include("imprinted locus")
    end

    it "refuses two alleles that both read zero" do
      expect { allelic.assess(edited: 0, other: 0) }
        .to raise_error(RbBioLab::ValidationError, /nothing to compare/)
    end

    it "refuses a negative reading" do
      expect { allelic.assess(edited: -1, other: 2) }
        .to raise_error(RbBioLab::ValidationError, /cannot be negative/)
    end
  end

  describe RbBioLab::Integration::Verification do
    it "says durability at one level is durability of that level" do
      expect(verification.plan(levels: %w[methylation], time_points: [0, 28])[:notes].join(" "))
        .to include("durability of that level")
    end

    it "calls three levels in parallel the point at which the answer is one" do
      plan = verification.plan(levels: %w[methylation transcript protein],
                               time_points: [0, 14, 28])
      expect(plan[:enough]).to be(true)
    end

    it "says a single time point is a snapshot" do
      expect(verification.plan(levels: %w[methylation], time_points: [0])[:notes].join(" "))
        .to include("snapshot")
    end

    it "notes when no phenotype level is in the plan" do
      expect(verification.plan(levels: %w[methylation protein], time_points: [0, 28])[:notes]
               .join(" ")).to include("No phenotype level")
    end

    it "asks for an interval long enough for the cells to divide" do
      expect(verification.plan(levels: %w[methylation], time_points: [0, 28])[:notes].join(" "))
        .to include("divide several times")
    end

    it "refuses a plan with no time point" do
      expect { verification.plan(levels: %w[protein], time_points: []) }
        .to raise_error(RbBioLab::ValidationError, /time point/)
    end

    it "reads a series where one level held and another moved as the divergence" do
      answer = verification.read(methylation: [1.0, 1.0, 0.95], transcript: [0.2, 0.6, 1.0])
      expect(answer[:divergent]).to be(true)
      expect(answer[:notes].join(" ")).to include("no longer evidence")
    end

    it "makes no trend from a single time point" do
      answer = verification.read(protein: [0.4])
      expect(answer[:holding][:protein]).to be_nil
    end

    it "says the claim is the span of the series and nothing beyond it" do
      expect(verification.read(protein: [1.0, 0.4])[:notes].join(" "))
        .to include("nothing beyond it")
    end
  end

  describe RbBioLab::Integration::Threshold do
    let(:points) { { 1.0 => 1.0, 0.6 => 0.9, 0.4 => 0.5, 0.2 => 0.1 } }

    it "refuses to fit a threshold for a person, by name" do
      expect { threshold.fit(points, system: "human", readout: "viability") }
        .to raise_error(RbBioLab::SafetyRefusal, /human/)
    end

    it "refuses every spelling of a person" do
      %w[Human homo_sapiens patient person donor].each do |name|
        expect { threshold.fit(points, system: name, readout: "x") }
          .to raise_error(RbBioLab::SafetyRefusal)
      end
    end

    it "says the refusal is the no-human-dose rule under another name" do
      threshold.fit(points, system: "patient", readout: "x")
    rescue RbBioLab::SafetyRefusal => e
      expect(e.reasons.join(" ")).to include("no-human-dose refusal under another name")
    end

    it "fits the crossing in an animal system and brackets it with measured points" do
      answer = threshold.fit(points, system: "mouse", readout: "viability")
      expect(answer[:threshold]).to be_between(0.4, 0.6)
      expect(answer[:bracketed_by]).to eq([0.4, 0.6])
    end

    it "says on every fit that this is not a model of a patient" do
      expect(threshold.fit(points, system: "mouse", readout: "x")[:notes].join(" "))
        .to include("not a model of a patient")
    end

    it "says the threshold is no more precise than the gap between the points" do
      expect(threshold.fit(points, system: "mouse", readout: "x")[:notes].join(" "))
        .to include("no more precise than the gap")
    end

    it "reports no crossing where the readout did not respond, without inventing one" do
      flat = { 1.0 => 1.0, 0.6 => 1.0, 0.2 => 1.0 }
      answer = threshold.fit(flat, system: "mouse", readout: "x")
      expect(answer[:threshold]).to be_nil
      expect(answer[:notes].join(" ")).to include("No crossing was found")
    end

    it "refuses fewer than three points" do
      expect { threshold.fit({ 1.0 => 1.0, 0.2 => 0.1 }, system: "mouse", readout: "x") }
        .to raise_error(RbBioLab::ValidationError, /three points/)
    end

    it "refuses a system it does not know" do
      expect { threshold.fit(points, system: "dragon", readout: "x") }
        .to raise_error(RbBioLab::UnknownComponentError, /organoid/)
    end

    it "points back at the peptide check the protein measurement rests on" do
      expect(threshold.fit(points, system: "mouse", readout: "x")[:notes].join(" "))
        .to include("could not see the edit")
    end
  end

  describe "what this version refuses to say" do
    it "calculates no human dose, exposure or threshold anywhere" do
      expect do
        threshold.fit({ 1.0 => 1.0, 0.5 => 0.5, 0.1 => 0.1 }, system: "human",
                                                              readout: "x")
      end
        .to raise_error(RbBioLab::SafetyRefusal)
    end

    it "never says which of two disagreeing measurements is correct" do
      answer = disagreement.find({ transcript: 0.2, protein: 1.0 }, cell_type: "HEK293")
      expect(answer.to_s).not_to match(/the (transcript|protein) measurement is wrong/i)
    end

    it "never gives an efficiency as a fold-change of its own" do
      answer = chain.build({ protein: 0.25 }, cell_type: "HEK293")
      expect(answer.to_s).not_to match(/\d+(\.\d+)?-fold/)
    end
  end
end
