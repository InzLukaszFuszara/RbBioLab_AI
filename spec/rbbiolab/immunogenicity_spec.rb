# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require "spec_helper"
require "tmpdir"

RSpec.describe "immunogenicity" do
  describe RbBioLab::Immunogenicity::PriorImmunity do
    it "reports each study rather than a prevalence" do
      measurements = described_class.for(:SpCas9)
      expect(measurements.length).to be >= 2
      expect(measurements.map(&:citation).uniq.length).to eq(measurements.length)
      expect(measurements).to all(satisfy { |entry| !entry.assay.to_s.empty? })
    end

    it "shows the disagreement between studies rather than averaging it" do
      spread = described_class.spread(:SpCas9)
      expect(spread[:lowest][:percent]).to eq("2.5 %")
      expect(spread[:highest][:percent]).to eq("58.0 %")
      expect(spread[:notes].join(" ")).to include("differ by more than threefold")
    end

    it "says that the assay decides the number" do
      expect(described_class.spread(:SaCas9)[:notes])
        .to include(described_class::PREVALENCE_IS_AN_ASSAY)
    end

    it "is not an eligibility rule, and says so" do
      expect(described_class.spread(:AAV8)[:notes])
        .to include(described_class::NOT_AN_ELIGIBILITY_RULE)
      expect(described_class.second_dose).to include(described_class::NOT_AN_ELIGIBILITY_RULE)
    end

    it "carries the cohort and the population with every figure" do
      described_class.all.each do |entry|
        expect(entry.population).not_to be_empty
        expect(entry.share).to be_between(0, 1)
      end
    end

    it "refuses an antigen nobody measured rather than answering nothing" do
      expect { described_class.for(:Cas12a) }
        .to raise_error(RbBioLab::UnknownComponentError, /not that nobody is immune/)
    end

    it "says a second dose is a different question" do
      expect(described_class.second_dose.join(" ")).to include("re-dosing with the same serotype")
    end
  end

  describe RbBioLab::Immunogenicity::Epitopes do
    let(:protein) { "MKRTADGSEFESPKKKRKVIIILLLVVVFFFKKRRHH" }

    it "enumerates the peptides of a class's usual length" do
      peptides = described_class.peptides(protein, length: 9)
      expect(peptides.length).to eq(protein.length - 8)
      expect(peptides.first.sequence.length).to eq(9)
    end

    it "says a peptide is not an epitope, on every map" do
      expect(described_class.map(protein)[:notes])
        .to include(described_class::A_PEPTIDE_IS_NOT_AN_EPITOPE)
    end

    it "calculates no binding score of its own and says why" do
      answer = described_class.map(protein)
      expect(answer[:predicted]).to be_nil
      expect(answer[:notes]).to include(described_class::NO_BINDING_SCORE)
      expect(described_class::NO_BINDING_SCORE).to include("Apache-2.0")
      expect(described_class::NO_BINDING_SCORE).to include("cannot be redistributed")
    end

    it "knows what each MHC class presents" do
      expect(described_class.presentation(:i)[:usual]).to eq(9)
      expect(described_class.presentation(:ii)[:lengths]).to include(15)
    end

    it "finds a characterised epitope in a protein and keeps its evidence" do
      known = described_class::Known.new(sequence: "ESPKKKRKV", allele: "HLA-A*02:01",
                                         outcome: "Positive", reference: "12345678")
      found = described_class.known_in(protein, [known])
      expect(found.first.start).to eq(11)
      expect(found.first.claim.level.name).to eq(:published_once)
    end

    it "says an empty match is a statement about the file" do
      answer = described_class.map(protein, epitopes: [])
      expect(answer[:notes].join(" ")).to include("a statement about the file")
    end

    it "reads an IEDB export the user downloaded" do
      Dir.mktmpdir do |dir|
        path = File.join(dir, "iedb.csv")
        File.write(path, "Epitope,Allele,Assay,Outcome,Reference\n" \
                         "ESPKKKRKV,HLA-A*02:01,tetramer,Positive,12345678\n")
        expect(described_class.read_iedb(path).first.sequence).to eq("ESPKKKRKV")
      end
    end

    it "refuses a peptide list with no protein" do
      expect { described_class.peptides("") }
        .to raise_error(RbBioLab::ValidationError, /needs a protein sequence/)
    end
  end

  describe RbBioLab::Immunogenicity::Predictors do
    after { described_class.clear }

    it "ships nothing, and names the terms of the two worth installing" do
      expect(described_class.all).to be_empty
      expect(described_class.known[:mhcflurry][:licence]).to eq("Apache-2.0")
      expect(described_class.known[:netmhcpan][:redistributable]).to be false
    end

    it "names the licence when a predictor is asked for and is not installed" do
      expect { described_class[:netmhcpan] }
        .to raise_error(RbBioLab::UnknownComponentError, /DTU academic licence/)
    end

    it "runs a predictor the user registered, with its version on the answer" do
      described_class.register(:stub, version: "1.0") do |peptides, allele:|
        peptides.map { |peptide| { peptide: peptide, measure: allele ? 0.5 : nil } }
      end
      answer = described_class.run(:stub, %w[AAAAAAAAA], allele: "HLA-A*02:01")
      expect(answer[:version]).to eq("1.0")
      expect(answer[:note]).to include("not an immune response")
    end

    it "refuses a predictor with no callable" do
      expect { described_class.register(:empty, version: "1.0") }
        .to raise_error(RbBioLab::Error, /needs a callable/)
    end
  end

  describe RbBioLab::Immunogenicity::Neoantigens do
    let(:edited) { "MKRTADGSEFQQWWYYRRTT" }
    let(:reference) { ["MKRTADGSEFESPKKKRKV"] }

    it "lists only the peptides absent from the reference proteome" do
      found = described_class.novel(edited, reference: reference, length: 9)
      expect(found.map(&:sequence)).to all(satisfy { |peptide| !reference.first.include?(peptide) })
    end

    it "marks the peptides that span the junction" do
      answer = described_class.assess(edited, reference: reference, junction: 11)
      expect(answer[:spanning]).to be_positive
      expect(answer[:notes].join(" ")).to include("span the junction")
    end

    it "says a novel peptide is not a presented one" do
      expect(described_class.assess(edited, reference: reference)[:notes])
        .to include(described_class::NOVEL_IS_NOT_PRESENTED)
    end

    it "gives the tolerance argument where there is something novel" do
      expect(described_class.assess(edited, reference: reference)[:notes])
        .to include(described_class::TOLERANCE_ARGUMENT)
    end

    it "warns that an empty answer may be a wrong proteome" do
      answer = described_class.assess("MKRTADGSEF", reference: ["MKRTADGSEF"])
      expect(answer[:novel]).to be_empty
      expect(answer[:notes].join(" ")).to include("Check that the proteome is the right one")
    end

    it "refuses a comparison with no proteome" do
      expect { described_class.novel(edited, reference: []) }
        .to raise_error(RbBioLab::ValidationError, /needs a reference proteome/)
    end
  end

  describe RbBioLab::Immunogenicity::Deimmunisation do
    let(:protein) { "MKRTADGSEFCPGIIILLLVVV" }

    it "offers conservative substitutions and applies none" do
      answer = described_class.options(protein, epitope: "FCPGIIILL")
      expect(answer[:substitutions]).not_to be_empty
      expect(answer[:substitutions]).to all(include(:label, :isoelectric_point))
      expect(answer[:notes]).to include(described_class::NOT_AN_OPTIMISER)
    end

    it "says epitope removal and function pull against each other" do
      expect(described_class.options(protein, epitope: "FCPGIIILL")[:notes])
        .to include(described_class::THE_TWO_PULL_APART)
    end

    it "warns at cysteine, proline and glycine" do
      answer = described_class.options(protein, epitope: "FCPGIIILL")
      cautions = answer[:substitutions].filter_map { |entry| entry[:caution] }.join(" ")
      expect(cautions).to include("disulphide")
      expect(cautions).to include("backbone")
    end

    it "reports what each substitution does to the protein's properties" do
      answer = described_class.options(protein, epitope: "FCPGIIILL")
      expect(answer[:substitutions].first).to include(:isoelectric_shift, :hydrophobic_windows)
    end

    it "refuses an epitope that is not in the protein" do
      expect { described_class.options(protein, epitope: "QQQQQQQQQ") }
        .to raise_error(RbBioLab::ValidationError, /does not occur in the sequence/)
    end
  end

  describe RbBioLab::Immunogenicity::Peptidomics do
    it "writes the experiment down with the reason for each requirement" do
      plan = described_class.plan(antigen: "SpCas9", peptides: %w[KRTADGSEF])
      expect(plan[:requirements].keys).to include(:cells, :antibody, :typing)
      expect(plan[:reasoning][:cells]).to include("copies per cell")
    end

    it "names what each control rules out" do
      expect(described_class.controls[:isotype]).to include("stuck to the beads")
      expect(described_class.controls[:unedited]).to include("not the editor's")
    end

    it "says a construct is not declared safe for a patient" do
      expect(described_class.plan(antigen: "SpCas9")[:notes])
        .to include(described_class::NOT_A_SAFETY_RESULT)
    end

    it "asks for a heavy-labelled spike before a targeted run" do
      expect(described_class.plan(antigen: "SpCas9", peptides: %w[KRTADGSEF])[:notes].join(" "))
        .to include("before the run, not after it")
    end

    it "treats a peptide not found as not an absence" do
      answer = described_class.read(%w[KRTADGSEF], expected: %w[KRTADGSEF MISSINGPEP])
      expect(answer[:not_found]).to eq(["MISSINGPEP"])
      expect(answer[:notes]).to include(described_class::ABSENCE_IS_NOT_ABSENCE)
    end

    it "calls a found peptide a measurement that outranks the predictions" do
      answer = described_class.read(%w[KRTADGSEF], expected: %w[KRTADGSEF])
      expect(answer[:claims].first[:evidence]).to eq(:measured_here)
      expect(answer[:notes].join(" ")).to include("outranks every prediction")
    end

    it "points at the peptides nobody predicted" do
      answer = described_class.read(%w[QQWWYYRRT], expected: %w[KRTADGSEF])
      expect(answer[:unexpected]).to eq(["QQWWYYRRT"])
      expect(answer[:notes].join(" ")).to include("a prediction's misses")
    end

    it "refuses a plan with no antigen named" do
      expect { described_class.plan(antigen: "") }
        .to raise_error(RbBioLab::ValidationError, /name the antigen/)
    end
  end
end
