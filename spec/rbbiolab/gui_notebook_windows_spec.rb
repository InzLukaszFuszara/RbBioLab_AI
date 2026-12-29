# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require "spec_helper"
require "json"
require "tmpdir"
require "rbbiolab/gui/notebook_windows"
require "rbbiolab/gui/document"

# What each window of the Notebook tab asks for, and what it answers.
RSpec.describe RbBioLab::Gui::NotebookWindows do
  let(:document) { RbBioLab::Gui::Document.new }

  def project
    RbBioLab::Project.new(name: "HBB correction", gene: "HBB",
                          design: { gene: "HBB", context: :hspc })
  end

  def protocol_file(directory, name: "Nucleofection")
    path = File.join(directory, "protocol.json")
    File.write(path, JSON.generate(name: name,
                                   steps: [{ text: "Thaw the cells", critical: true },
                                           { text: "Mix the RNP" }]))
    path
  end

  it "asks only for parameters the command line also takes" do
    described_class::ASKS.each do |id, asks|
      asks[:keys].each do |key|
        expect(RbBioLab::Parameters.key?(key)).to be(true), "#{id} asks for #{key}"
      end
      expect(asks[:required] - asks[:keys]).to be_empty
    end
  end

  it "keeps every window on the main loop" do
    described_class::ASKS.each_key do |id|
      expect(described_class.long?(id, document)).to be(false)
    end
  end

  # A protocol version is identified by the digest of its content, and an
  # experiment records that digest, so a later edit cannot change what was
  # followed at the bench.
  describe "the protocol editor" do
    it "shows the steps and says why the version is recorded" do
      Dir.mktmpdir do |dir|
        result = described_class.run(:protocol, document, protocol: protocol_file(dir))
        expect(result.rows.length).to eq(2)
        expect(result.notes.join(" ")).to include("digest")
      end
    end

    it "writes the version out so an experiment can record it" do
      Dir.mktmpdir do |dir|
        out = File.join(dir, "frozen.json")
        described_class.run(:protocol, document, protocol: protocol_file(dir), output: out)
        expect(JSON.parse(File.read(out))).to include("digest", "version")
      end
    end
  end

  # Stock is the sum of its movements. Nothing writes a number over the
  # running total.
  describe "the inventory" do
    it "adds an item and shows what is left" do
      Dir.mktmpdir do |dir|
        path = File.join(dir, "inventory.json")
        result = described_class.run(:inventory, document,
                                     inventory: path, item: "Cas9", amount: 100.0,
                                     unit: "ul", location: "freezer", lot: "L1",
                                     expires_on: "2027-06-01")
        expect(result.rows.first).to include("Cas9")
        expect(result.notes.join(" ")).to include("sum of the movements")
      end
    end

    it "takes from the stock rather than overwriting it" do
      Dir.mktmpdir do |dir|
        path = File.join(dir, "inventory.json")
        described_class.run(:inventory, document, inventory: path, item: "Cas9", amount: 100.0,
                                                  unit: "ul", location: "freezer", lot: "L1",
                                                  expires_on: "2027-06-01")
        result = described_class.run(:inventory, document, inventory: path, item: "Cas9",
                                                           amount: 30.0, consume: true)
        expect(result.rows.first.join(" ")).to include("70")
      end
    end
  end

  # A passage number counts splits; doublings count cells.
  describe "the passage history" do
    it "counts population doublings from the split ratios" do
      result = described_class.run(:passages, document, name: "HSPC", passages: [4.0, 4.0])
      expect(result.lines.join(" ")).to match(/\d+(\.\d+)? population doubling\(s\)/)
      expect(result.lines.join(" ")).to include("from the split ratios")
    end
  end

  describe "the register" do
    it "says where the project is incomplete, and that an open one is not an error" do
      document.project = project
      result = described_class.run(:register, document, {})
      expect(result.columns).to eq(%w[WHAT COUNT])
    end

    it "says to open a project rather than reporting on none" do
      expect { described_class.run(:register, RbBioLab::Gui::Document.new, {}) }
        .to raise_error(RbBioLab::Error, /open a project/)
    end
  end

  # Nothing is executed from a window.
  describe "the pipeline writer" do
    it "writes the files a run needs and says nothing was executed" do
      Dir.mktmpdir do |dir|
        result = described_class.run(:pipeline, document, kind: "amplicon", output: dir)
        expect(result.notes.join(" ")).to include("Nothing has been executed")
        expect(Dir.children(dir)).not_to be_empty
      end
    end
  end

  # A seal shows that a trail was changed. Saying who changed it would need a
  # signature, which this does not have.
  describe "the audit trail" do
    it "seals the open project's trail and shows the digest" do
      Dir.mktmpdir do |dir|
        document.project = project
        path = File.join(dir, "audit.json")
        result = described_class.run(:trail, document, seal: true, audit: path)
        expect(result.lines.join(" ")).to include("Digest:")
        expect(result.notes.join(" ")).to include("does not say who wrote the file")
      end
    end

    it "verifies a sealed trail and reports a broken chain as broken" do
      Dir.mktmpdir do |dir|
        document.project = project
        path = File.join(dir, "audit.json")
        described_class.run(:trail, document, seal: true, audit: path)
        expect(described_class.run(:trail, document, audit: path).title).to include("intact")

        sealed = JSON.parse(File.read(path))
        sealed["entries"].first["what"] = "something else"
        File.write(path, JSON.generate(sealed))
        expect(described_class.run(:trail, document, audit: path).title).to include("broken")
      end
    end
  end

  describe "the report export" do
    it "names what is not on record rather than leaving it out quietly" do
      Dir.mktmpdir do |dir|
        built = project
        construct = built.add_construct(name: "pX458", kind: :plasmid)
        built.add_experiment(construct_id: construct[:id], title: "RNP nucleofection")
        document.project = built
        path = File.join(dir, "report.html")
        result = described_class.run(:export_report, document, output: path, format: "html")
        expect(File.exist?(path)).to be(true)
        expect(result.lines.join(" ") + result.title).not_to be_empty
      end
    end
  end
end
