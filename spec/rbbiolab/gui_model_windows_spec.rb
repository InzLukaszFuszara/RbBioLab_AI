# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require "spec_helper"
require "tmpdir"
require "rbbiolab/gui/model_windows"
require "rbbiolab/gui/document"

# What each window of the Model tab asks for, and what it answers.
RSpec.describe RbBioLab::Gui::ModelWindows do
  let(:document) { RbBioLab::Gui::Document.new }
  let(:pdb) { File.expand_path("../../examples/1A8O.pdb", __dir__) }
  let(:spacer) { "GTAACGGCAGACTTCTCCTC" }

  it "asks only for parameters the command line also takes" do
    described_class::ASKS.each do |id, asks|
      asks[:keys].each do |key|
        expect(RbBioLab::Parameters.key?(key)).to be(true), "#{id} asks for #{key}"
      end
      expect(asks[:required] - asks[:keys]).to be_empty
    end
  end

  it "leaves the main loop only where the work is long or goes to the network" do
    %i[fetch_structure secondary dynamics].each do |id|
      expect(described_class.long?(id, document)).to be(true)
    end
    %i[hybridisation folding mfe kinetics complex viewer].each do |id|
      expect(described_class.long?(id, document)).to be(false)
    end
  end

  describe "the structure window" do
    it "describes what is in the model" do
      result = described_class.run(:fetch_structure, document, file: pdb)
      expect(result.title).to include("1A8O")
      expect(result.lines.join(" ")).to match(/\d+ residue\(s\), \d+ atom\(s\)/)
    end

    it "keeps the model, so the next window does not read it again" do
      described_class.run(:fetch_structure, document, file: pdb)
      expect(document.structure).not_to be_nil
      expect(described_class.run(:secondary, document, {}).columns).to include("CHAIN")
    end

    it "says what to give rather than fetching something nobody asked for" do
      expect { described_class.run(:fetch_structure, document, {}) }
        .to raise_error(RbBioLab::Error, /PDB id or a UniProt/)
    end
  end

  describe "secondary structure" do
    # A method that agreed with nothing would be a method to distrust, so how
    # far it agrees with the depositor's own records travels with it.
    it "says how far it agrees with what the depositor recorded" do
      result = described_class.run(:secondary, document, file: pdb)
      expect(result.notes.join(" ")).to match(/helix: \d+ recorded, \d+ assigned/)
      expect(result.notes.join(" ")).to include("Basis:")
    end
  end

  describe "hybridisation" do
    it "says which nearest-neighbour table it used" do
      result = described_class.run(:hybridisation, document, spacer: spacer)
      expect(result.title).to include("kcal/mol")
      expect(result.notes.join(" ")).to include("Sugimoto")
      expect(result.lines.join(" ")).to include("RNA:DNA heteroduplex")
    end
  end

  describe "folding and the MFE structure" do
    it "draws the dot-bracket line under the sequence it belongs to" do
      result = described_class.run(:mfe, document, spacer: "GGGAAACCCUUUGGGAAACCC")
      sequence, structure = result.lines.join("\n").split("\n").first(2)
      expect(structure.length).to eq(sequence.length)
    end

    # The stacking terms are measured; the loop penalties are the project's
    # own. A ΔG printed without that is a number someone will quote.
    it "says the absolute energy is not a measurement" do
      result = described_class.run(:mfe, document, spacer: "GGGAAACCCUUUGGGAAACCC")
      expect(result.notes.join(" ")).to match(/not a measurement|own loop/i)
    end

    it "says plainly when a guide folds into nothing" do
      result = described_class.run(:folding, document, spacer: "AAAAAAAAAAAAAAAAAAAA")
      expect(result.notes.join(" ")).to match(/No hairpin|none/i)
    end
  end

  describe "the dynamics hand-off" do
    it "writes the inputs and says nothing was simulated" do
      Dir.mktmpdir do |dir|
        result = described_class.run(:dynamics, document,
                                     file: pdb, engine: "gromacs", output: dir)
        expect(result.lines.join(" ")).to include("Simulated: nothing")
        expect(Dir.children(dir)).not_to be_empty
      end
    end
  end

  # A time course for a person is the shape of a human dose, so kinetics
  # refuses one — in the domain layer, with the window showing the refusal.
  describe "kinetics" do
    it "gives the time course for an animal" do
      result = described_class.run(:kinetics, document, species: "mouse", weight: 0.02)
      expect(result.columns).to eq(%w[TIMEPOINT VECTOR PRODUCT])
      expect(result.rows).not_to be_empty
    end

    %w[human person patient].each do |name|
      it "refuses #{name}" do
        result = described_class.run(:kinetics, document, species: name)
        expect(result).to be_refusal
      end
    end
  end

  describe "the viewer" do
    it "draws the model and says who drew it" do
      Dir.mktmpdir do |dir|
        path = File.join(dir, "structure.png")
        result = described_class.run(:viewer, document, file: pdb, output: path)
        expect(File.size(path)).to be > 0
        expect(result.notes.join(" ")).to include("CPU rasteriser")
      end
    end
  end
end
