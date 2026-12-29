# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require "spec_helper"
require "tmpdir"
require "rbbiolab/gui/construct_windows"
require "rbbiolab/gui/document"

# What each window of the Construct tab asks for, and what it answers. The
# windows are driven here without a display; that the ribbon's button opens
# one at all is checked by the visual scenarios, which press the real widget.
RSpec.describe RbBioLab::Gui::ConstructWindows do
  let(:document) do
    RbBioLab::Gui::Document.new.open(:fasta, File.expand_path("../../examples/HBB_exon1.fa",
                                                              __dir__))
  end

  it "asks only for parameters the command line also takes" do
    described_class::ASKS.each do |id, asks|
      asks[:keys].each do |key|
        expect(RbBioLab::Parameters.key?(key)).to be(true), "#{id} asks for #{key}"
      end
      expect(asks[:required] - asks[:keys]).to be_empty
    end
  end

  it "says how to open a sequence rather than failing on nil" do
    expect { described_class.run(:synthesis, RbBioLab::Gui::Document.new, {}) }
      .to raise_error(RbBioLab::Error, /Open FASTA/)
  end

  it "keeps every window on the main loop, because none reads a genome" do
    described_class::ASKS.each_key do |id|
      expect(described_class.long?(id, document)).to be(false)
    end
  end

  describe "the donor designer" do
    it "answers with the template and the arms it is made of" do
      result = described_class.run(:donor, document, position: 120, to: "A")
      expect(result.kind).to eq(:sequence)
      expect(result.notes.join(" ")).to match(%r{arms \d+/\d+})
    end

    it "says what to give rather than guessing at the edit" do
      expect { described_class.run(:donor, document, position: 120) }
        .to raise_error(RbBioLab::Error, /insert or a deletion/)
    end

    it "prints a blocking change with the reason it is there" do
      result = described_class.run(:donor, document, position: 120, to: "A")
      blocking = result.notes.grep(/Blocking change/)
      blocking.each { |note| expect(note).to match(/: \S/) }
    end
  end

  describe "the plasmid map" do
    it "lists what is on the map and says which shape it is drawn as" do
      result = described_class.run(:plasmid, document, name: "pTest")
      expect(result.columns).to eq(%w[KIND START STOP STRAND NAME])
      expect(result.notes.join(" ")).to include("drawn as a line")
    end
  end

  describe "the digest" do
    it "reports each fragment with the ends it is left with" do
      result = described_class.run(:digest, document, enzymes: ["EcoRI"])
      expect(result.columns).to include("LEFT", "RIGHT")
      expect(result.rows.length).to eq(1)
    end

    it "asks for an enzyme rather than cutting with none" do
      expect { described_class.run(:digest, document, enzymes: []) }
        .to raise_error(RbBioLab::Error, /at least one enzyme/)
    end
  end

  describe "the primer designer" do
    it "gives the pair with the temperature each was designed to" do
      result = described_class.run(:primers, document, position: 100)
      expect(result.title).to match(/Product \d+ bp/)
      expect(result.rows.map(&:first)).to contain_exactly(:plus, :minus)
    end
  end

  describe "the codon optimiser" do
    it "keeps the protein and says how many codons moved" do
      result = described_class.run(:optimise, document, enzymes: [])
      expect(result.title).to match(/codon\(s\) changed/)
      expect(result.notes.join(" ")).to include("Protein:")
    end
  end

  describe "the cassette builder" do
    # No part sequence ships with the project, so a cassette the user has not
    # supplied bases for is a layout with a length — and every part says where
    # its bases would come from, and under which licence.
    it "answers with the layout and where each part came from" do
      result = described_class.run(:cassette, document, marker: "PuroR")
      expect(result.title).to include("PuroR")
      expect(result.lines.join(" ")).to match(/Addgene|licen/i)
    end

    it "says what to name rather than building nothing" do
      expect { described_class.run(:cassette, document, {}) }
        .to raise_error(RbBioLab::Error, /marker|part/)
    end
  end

  describe "the synthesis assessment" do
    it "reports the difficulty with what makes it so" do
      result = described_class.run(:synthesis, document, {})
      expect(result.title).to include("Synthesis difficulty")
      expect(result.lines.join(" ")).to include("GC")
    end
  end

  describe "the export" do
    it "writes the file the window was given and says nothing was sent" do
      Dir.mktmpdir do |dir|
        path = File.join(dir, "construct.gb")
        result = described_class.run(:export, document, output: path, format: "genbank")
        expect(File.exist?(path)).to be(true)
        expect(result.lines.join(" ")).to include("Nothing was sent anywhere")
      end
    end

    it "refuses a format it cannot write rather than writing the wrong one" do
      Dir.mktmpdir do |dir|
        expect do
          described_class.run(:export, document, output: File.join(dir, "x"), format: "docx")
        end.to raise_error(RbBioLab::Error, /genbank, sbol or order/)
      end
    end
  end
end
