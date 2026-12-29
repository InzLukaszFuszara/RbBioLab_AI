# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require "spec_helper"

RSpec.describe "replacements written in place of third-party software" do
  describe RbBioLab::Model::SecondaryStructure do
    # 1A8O, the HIV capsid C-terminal domain, is in examples/ with the
    # depositor's own HELIX records, so the assignment can be checked against
    # a real structure rather than against a fixture written to pass.
    let(:helical) { RbBioLab::Model::Structure.read("examples/1A8O.pdb") }

    it "assigns helices that match the depositor's own records" do
      agreement = described_class.agreement(helical)
      expect(agreement.recorded).to be > 40
      expect(agreement.fraction).to be >= 0.9
      expect(agreement.only_recorded).to eq(0)
    end

    it "finds the helix boundaries the file records" do
      segments = described_class.assign(helical).segments.select { |item| item.code == :H }
      expect(segments.map(&:from)).to include(161, 179, 189, 196, 211)
    end

    it "reports a mostly helical protein as mostly helical" do
      assignment = described_class.assign(helical)
      expect(assignment.fraction(:helix)).to be > 0.5
      expect(assignment.fraction(:strand)).to eq(0.0)
      expect(assignment.strings["A"]).to match(/H{8,}/)
    end

    it "says how it works and what it does not do" do
      assignment = described_class.assign(helical)
      expect(assignment.basis).to include("Kabsch and Sander 1983")
      expect(assignment.basis).to include("not DSSP's code")
      expect(assignment.limits.join(" ")).to include("Bend (S) and chirality are not assigned")
    end

    it "computes the published hydrogen-bond energy" do
      # A textbook alpha-helical geometry: O...N near 2.9 A gives a bond well
      # below the -0.5 kcal/mol cutoff.
      acceptor = { "O" => [0.0, 0.0, 0.0], "C" => [-1.2, 0.0, 0.0] }
      energy = described_class.energy(acceptor, [2.9, 0.0, 0.0], [1.9, 0.0, 0.0])
      expect(energy).to be < described_class::CUTOFF
    end

    it "refuses a structure with no protein backbone" do
      nucleic = RbBioLab::Model::Structure.parse(<<~PDB, id: "TEST")
        ATOM      1  P    DA A   1      10.000  10.000  10.000  1.00 20.00           P
      PDB
      expect { described_class.assign(nucleic) }
        .to raise_error(RbBioLab::Error, /no protein backbone/)
    end

    it "calls a difference with the file a difference, not an error" do
      expect(described_class.agreement(helical).note).to include("not an error on either side")
    end
  end

  describe RbBioLab::Model::Folding do
    it "folds a palindromic stem into the stem it is" do
      fold = described_class.mfe("GGGGAAAACCCC")
      expect(fold.structure).to eq("((((....))))")
      expect(fold.energy).to be < 0
      expect(fold.pair_count).to eq(4)
    end

    it "finds both hairpins of a two-hairpin sequence" do
      fold = described_class.mfe("GGGAAACCCAAGGGAAACCC")
      expect(fold.structure).to eq("(((...)))..(((...)))")
    end

    it "leaves a sequence that cannot pair unfolded" do
      fold = described_class.mfe("AAAAAAAAAAAA")
      expect(fold).to be_unfolded
      expect(fold.energy).to eq(0.0)
      expect(fold.notes.join(" ")).to include("single strand")
    end

    it "finds the terminal stem-loop of the Cas9 scaffold" do
      scaffold = "GUUUUAGAGCUAGAAAUAGCAAGUUAAAAUAAGGCUAGUCCGUUAUCAACUUGAAAAAGUGGCACCGAGUCGGUGC"
      fold = described_class.mfe(scaffold)
      expect(fold.structure).to end_with("((((((...))))))")
      expect(fold.pair_count).to be > 10
    end

    it "reads DNA as RNA" do
      expect(described_class.mfe("GGGGTTTTCCCC").sequence).to eq("GGGGUUUUCCCC")
    end

    it "takes a parameter table of your own" do
      flat = %w[A C G U].product(%w[A C G U]).to_h { |pair| [pair.join, -5.0] }
      fold = described_class.mfe("GGGGAAAACCCC", stacks: flat)
      expect(fold.notes.join(" ")).to include("the parameter table you supplied")
      expect(fold.energy).to be < described_class.mfe("GGGGAAAACCCC").energy
    end

    it "says which of its parameters are measured and which are its own" do
      expect(described_class::PARAMETERS[:hairpin][:own]).to be false
      expect(described_class::PARAMETERS[:internal][:own]).to be true
      expect(described_class::LIMITS.join(" "))
        .to include("the absolute free energy is not a measurement")
    end

    it "says why it exists rather than calling ViennaRNA" do
      expect(described_class::LIMITS.join(" ")).to include("Pseudoknots")
      expect(described_class.instance_variable_defined?(:@vienna)).to be false
    end

    it "refuses a sequence too short to fold" do
      expect { described_class.mfe("GGC") }.to raise_error(RbBioLab::Error, /at least/)
    end
  end
end
