# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require "spec_helper"
require "rbbiolab"
require "rbbiolab/gui/model_windows"
require "rbbiolab/gui/document"
require "rbbiolab/gui/windows"

# The two windows added in v3.2.0: the ensemble of structures an RNA takes, and
# what it costs to hold a window of it open.
RSpec.describe RbBioLab::Gui::ModelWindows do
  let(:document) { RbBioLab::Gui::Document.new }
  let(:hairpin) { "GGGAAACCCUUUGGGAAACCC" }

  def run(id, values)
    described_class.run(id, document, values)
  end

  describe "the ensemble window" do
    it "is a window of its own, covering the ensemble command" do
      expect(described_class::ASKS).to include(:ensemble, :opening)
      expect(RbBioLab::Gui::Windows::COVERS[:ensemble]).to eq(%w[ensemble])
    end

    it "puts the ensemble energy and the best structure's share in the title" do
      result = run(:ensemble, { spacer: hairpin })
      expect(result.title).to match(%r{kcal/mol over the ensemble})
      expect(result.title).to match(/taken \d+\.\d%/)
    end

    it "draws the centroid under the sequence it belongs to" do
      result = run(:ensemble, { spacer: hairpin })
      sequence = result.notes.find { |line| line.start_with?("Sequence") }
      centroid = result.notes.find { |line| line.start_with?("Centroid") }
      expect(sequence).to include(hairpin)
      expect(centroid.length).to eq(sequence.length)
    end

    it "lists the pairs with the probability the ensemble gives them" do
      result = run(:ensemble, { spacer: hairpin })
      expect(result.columns).to eq(%w[PAIR BASES PROBABILITY])
      expect(result.rows.first.last).to be_between(0.5, 1.0)
    end

    it "carries the limits that say an absolute energy is not a measurement" do
      result = run(:ensemble, { spacer: hairpin })
      expect(result.notes).to include(a_string_matching(/not report them as measurements/))
    end

    it "folds the open sequence when the field is left empty" do
      document.sequence = RbBioLab::Sequence.new(hairpin.tr("U", "T"), id: "test")
      result = run(:ensemble, {})
      expect(result.title).to match(/over the ensemble/)
    end

    it "folds the open sequence in the window that was there before it, too" do
      document.sequence = RbBioLab::Sequence.new(hairpin.tr("U", "T"), id: "test")
      expect(run(:mfe, {}).title).to include("kcal/mol")
    end

    it "asks for a sequence when there is none to fold" do
      expect { run(:ensemble, {}) }.to raise_error(RbBioLab::Error, /Open FASTA/)
    end
  end

  describe "the opening window" do
    it "gives the cost of opening the window in its title" do
      result = run(:opening, { spacer: hairpin, open_from: 1, open_length: 3 })
      expect(result.title).to match(%r{kcal/mol to open window 1-3})
    end

    it "marks the window under the sequence" do
      result = run(:opening, { spacer: hairpin, open_from: 4, open_length: 3 })
      marks = result.lines.last.split("\n").last
      expect(marks.index("^")).to eq(3)
      expect(marks.count("^")).to eq(3)
    end

    it "says a stem has to be opened before anything binds there" do
      result = run(:opening, { spacer: hairpin, open_from: 1, open_length: 3 })
      expect(result.notes).to include(a_string_matching(/pays for opening it first/))
    end

    it "counts the window from one, as the reader does" do
      result = run(:opening, { spacer: hairpin, open_from: 1, open_length: 1 })
      expect(result.title).to include("window 1-1")
    end

    it "opens eight bases when the length is left at its declared default" do
      expect(RbBioLab::Parameters.fetch(:open_length)[:default]).to eq(8)
      result = run(:opening, { spacer: hairpin, open_from: 1 })
      expect(result.title).to include("window 1-8")
    end

    it "never calls an opening energy a binding affinity" do
      result = run(:opening, { spacer: hairpin, open_from: 4, open_length: 3 })
      expect(result.notes).to include(a_string_matching(/not a binding affinity/))
    end
  end
end
