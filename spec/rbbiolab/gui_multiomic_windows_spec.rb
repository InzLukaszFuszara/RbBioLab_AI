# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require "spec_helper"
require "tmpdir"
require "rbbiolab"
require "rbbiolab/gui/multiomic_windows"
require "rbbiolab/gui/document"

# The windows that say which experiment would settle the question. These
# examples check in the window itself that every assay is shown with what it
# cannot settle, that the phasing window says short reads cannot do this, that
# a digest covering nothing says the assay would report both proteins alike,
# and that a bulk mean is never presented as a statement about a cell.
RSpec.describe RbBioLab::Gui::MultiomicWindows do
  let(:document) { RbBioLab::Gui::Document.new }
  let(:scratch) { @scratch }

  around do |example|
    Dir.mktmpdir("multiomic-windows") do |dir|
      @scratch = dir
      example.run
    end
  end

  def write(name, content)
    path = File.join(scratch, name)
    File.write(path, content)
    path
  end

  def run(id, values)
    described_class.run(id, document, values)
  end

  def protein_file
    write("protein.fa",
          ">edited\nMKRTADGSEKFESPKKRKVIIILLLVVVFFFQQQNNNWWWYYYSSSTTTGGGAAADDDEEEIIILLLVVV\n")
  end

  it "runs the four commands of this version, and the one v3.3.0 added" do
    expect(described_class::ASKS.keys).to eq(%i[assays phasing peptides mosaic modified])
  end

  it "declares a default for every optional dropdown, so none answers for the user" do
    optional = described_class::ASKS.flat_map do |id, asks|
      (asks[:keys] - asks[:required]).map { |key| [id, key] }
    end
    undefaulted = optional.select do |id, key|
      RbBioLab::Parameters.fetch(key)[:kind] == :choice &&
        described_class::DEFAULTS.dig(id, key).nil? &&
        RbBioLab::Parameters.fetch(key)[:default].nil?
    end
    expect(undefaulted).to be_empty
  end

  describe "the assay catalogue" do
    it "gives each assay a column for what it cannot settle" do
      expect(run(:assays, {}).columns).to include("CANNOT_SETTLE")
    end

    it "says that an assay's silence is not an answer" do
      expect(run(:assays, {}).notes.join(" ")).to include("silence is not an answer")
    end

    it "lists one family on its own when asked for one" do
      result = run(:assays, { family: "single_cell" })
      expect(result.rows.map { |row| row[2] }.uniq).to eq(["single_cell"])
    end

    it "shows what a plan of several assays leaves open" do
      result = run(:assays, { assays: %w[atac wgbs], aim: "did the edit open it?" })
      expect(result.columns).to include("LEAVES_OPEN")
    end
  end

  describe "the phasing window" do
    it "says in the title that short reads cannot give this" do
      expect(run(:phasing, { locus: "HBB" }).title).to include("short reads cannot give")
    end

    it "says in full why short reads cannot phase an edit with its methylation" do
      expect(run(:phasing, { locus: "HBB" }).notes.join(" "))
        .to include("Short reads cannot phase")
    end

    it "shows coverage per allele beside coverage at the locus" do
      expect(run(:phasing, { locus: "HBB" }).notes.join(" ")).to match(/per allele/)
    end

    it "names the steps of the run rather than running anything" do
      expect(run(:phasing, { locus: "HBB" }).rows.length).to be >= 4
    end
  end

  describe "the peptide coverage window" do
    it "says in the title when the assay would report both proteins identically" do
      result = run(:peptides, { residues: protein_file, region: "40-55", protease: "trypsin" })
      expect(result.title).to include("would report the edited and the unedited protein " \
                                      "identically")
    end

    it "offers the proteases that would see the region instead" do
      result = run(:peptides, { residues: protein_file, region: "40-55", protease: "trypsin" })
      expect(result.notes.join(" ")).to include("chymotrypsin would give")
    end

    it "says in the title how many usable peptides cover the edit where some do" do
      result = run(:peptides, { residues: protein_file, region: "2-10", protease: "trypsin" })
      expect(result.title).to match(/\A\d+ usable peptide/)
    end

    it "shows uniqueness as not checked where no proteome was given" do
      result = run(:peptides, { residues: protein_file, region: "2-10" })
      expect(result.rows.map { |row| row[4] }).to all(eq("not checked"))
    end

    it "refuses a region that is not written FIRST-LAST" do
      expect { run(:peptides, { residues: protein_file, region: "forty" }) }
        .to raise_error(RbBioLab::ValidationError, /FIRST-LAST/)
    end
  end

  describe "the window that shows what a mean hides" do
    it "shows several distributions for one measured mean" do
      expect(run(:mosaic, { mean: 0.5 }).rows.length).to eq(3)
    end

    it "says that a mean is not a statement about any cell" do
      expect(run(:mosaic, { mean: 0.5 }).notes.join(" "))
        .to include("not a statement about any cell")
    end

    it "names the assays that would tell the distributions apart" do
      expect(run(:mosaic, { mean: 0.5, readout: "methylation" }).notes.join(" "))
        .to include("per-read methylation")
    end
  end

  describe "what no window here says" do
    def every_text
      [run(:assays, {}), run(:phasing, { locus: "HBB" }),
       run(:peptides, { residues: protein_file, region: "2-10" }),
       run(:mosaic, { mean: 0.5 })].flat_map { |result| [result.title] + result.notes }
    end

    it "never calls a construct or a result safe for a patient" do
      expect(every_text.join(" ")).not_to match(/safe for (a|the) patient/)
    end

    it "never claims to have run an instrument or analysed raw data" do
      expect(every_text.join(" ")).not_to match(/we (ran|measured|sequenced)/i)
    end

    it "never gives an efficiency as a fold-change of its own" do
      expect(every_text.join(" ")).not_to match(/\d+(\.\d+)?-fold/)
    end
  end
end
