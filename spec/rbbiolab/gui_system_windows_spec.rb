# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require "spec_helper"
require "tmpdir"
require "rbbiolab/gui/system_windows"
require "rbbiolab/gui/document"

# The windows that belong to the application itself, and the four that write
# the project's own record.
RSpec.describe RbBioLab::Gui::SystemWindows do
  let(:document) { RbBioLab::Gui::Document.new }
  let(:examples) { File.expand_path("../../examples", __dir__) }

  def project(context: :hspc)
    RbBioLab::Project.new(name: "HBB correction", gene: "HBB",
                          design: { gene: "HBB", context: context })
  end

  it "asks only for parameters the command line also takes" do
    described_class::ASKS.each do |id, asks|
      asks[:keys].each do |key|
        expect(RbBioLab::Parameters.key?(key)).to be(true), "#{id} asks for #{key}"
      end
    end
  end

  describe "capabilities" do
    it "reports what was found, not what is supported in principle" do
      result = described_class.run(:capabilities, document, {})
      expect(result.rows.map(&:first)).to include("native", "render", "vulkan", "gui")
      expect(result.notes.join(" ")).to include("found when it looked")
    end
  end

  describe "about" do
    it "names both licences and says the work is research use only" do
      result = described_class.run(:about, document, {})
      expect(result.lines.join(" ")).to include("GPL-3.0-or-later", "CC BY-SA 4.0")
      expect(result.notes.join(" ")).to include("RESEARCH USE ONLY")
    end
  end

  describe "the cache window" do
    it "says where the cache sits and how many sources are restricted" do
      Dir.mktmpdir do |dir|
        result = described_class.run(:cache_status, document, cache_dir: dir)
        expect(result.notes.join(" ")).to include(dir, "restricted by their terms")
      end
    end
  end

  describe "preferences" do
    it "keeps a setting on the document and writes nothing else" do
      result = described_class.run(:preferences, document, offline: true, nuclease: "SaCas9")
      expect(document[:nuclease]).to eq("SaCas9")
      expect(result.notes.join(" ")).to include("last for this session")
    end
  end

  describe "applying a patient's variants" do
    it "keeps an invalidated candidate in the answer rather than dropping it" do
      document.open(:fasta, File.join(examples, "HBB_exon1.fa"))
      result = described_class.run(:apply_variants, document,
                                   variants: File.join(examples, "patient_HBB.vcf"))
      states = result.rows.map { |row| row[2] }
      expect(states).to include(:invalidated)
      expect(result.rows.length).to be > states.count(:valid)
      expect(result.notes.join(" ")).to include("never dropped")
    end
  end

  # add_construct goes through Project#add_construct, which enforces the gate,
  # so the refusal reaches this window without the window knowing about it.
  describe "writing the project's record" do
    it "adds a construct and then an experiment against it" do
      document.project = project
      expect(described_class.run(:add_construct, document, name: "pX458-HBB", kind: "plasmid"))
        .not_to be_refusal
      result = described_class.run(:add_experiment, document, construct: "pX458-HBB",
                                                              title: "RNP nucleofection")
      expect(result.title).to include("RNP nucleofection")
      expect(document.project.experiments.length).to eq(1)
    end

    it "refuses a construct for a germline design" do
      document.project = project(context: :zygote)
      expect(described_class.run(:add_construct, document, name: "pY", kind: "plasmid"))
        .to be_refusal
    end

    it "says which project to open rather than failing silently" do
      expect { described_class.run(:add_construct, document, name: "pX") }
        .to raise_error(RbBioLab::Error, /open or create a project/)
    end
  end

  describe "the audit trail" do
    it "reads the project's own trail and says a seal is not a signature" do
      document.project = project
      document.project.add_construct(name: "pX", kind: :plasmid)
      result = described_class.run(:audit_trail, document, {})
      expect(result.rows.map { |row| row[1] }).to include("construct_added")
      expect(result.notes.join(" ")).to include("does not say who wrote the file")
    end

    it "seals to a file when asked, and still claims no signature" do
      Dir.mktmpdir do |dir|
        document.project = project
        path = File.join(dir, "audit.json")
        result = described_class.run(:audit_trail, document, seal: true, audit: path)
        expect(File.exist?(path)).to be(true)
        expect(result.notes.join(" ")).to include("Digest:", "would need a signature")
      end
    end
  end
end
