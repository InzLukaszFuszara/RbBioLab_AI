# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require "spec_helper"
require "tmpdir"
require "rbbiolab"
require "rbbiolab/gui/analysis_windows"
require "rbbiolab/gui/document"

# The windows that write the workflows and the search database. These examples
# check in the window that no program needing somebody else's licence is on a
# default path, that the database window says what absence from the database
# means, that the database is treated as the patient's own data, and that an
# image named by tag is reported as unpinned.
RSpec.describe RbBioLab::Gui::AnalysisWindows do
  let(:document) { RbBioLab::Gui::Document.new }
  let(:scratch) { @scratch }

  around do |example|
    Dir.mktmpdir("analysis-windows") do |dir|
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

  def reference_file
    write("reference.fasta", ">sp|P68871|HBB_HUMAN haemoglobin beta\nMVHLTPEEKSAVTALWGK\n")
  end

  def allele_file
    write("alleles.fasta", ">HBB_allele_1\nATGGTGCATCTGACTCCTGAGGAGAAGTAA\n")
  end

  it "runs the five commands of this version and nothing else" do
    expect(described_class::ASKS.keys).to eq(%i[tools database methylome spectra provenance])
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

  describe "the programs window" do
    it "shows the licence of every program on screen" do
      expect(run(:tools, {}).columns).to include("LICENCE")
    end

    it "says of each whether a workflow may name it" do
      expect(run(:tools, {}).rows.map { |row| row[3] }.uniq)
        .to contain_exactly("may be named", "your own licence")
    end

    it "names the licence position of MSFragger and DIA-NN in the notes" do
      notes = run(:tools, {}).notes.join(" ")
      expect(notes).to include("academic use only")
      expect(notes).to include("1.9.2")
    end

    it "says nothing here is bundled" do
      expect(run(:tools, {}).notes.join(" ")).to include("ships with this application")
    end
  end

  describe "the search database window" do
    it "says in the title what the edited peptides would do without it" do
      result = run(:database, { proteome: reference_file, alleles: allele_file })
      expect(result.title).to include("nothing found")
    end

    it "lists the variant entries rather than the whole reference" do
      result = run(:database, { proteome: reference_file, alleles: allele_file })
      expect(result.rows.map { |row| row[1] }).to all(eq("predicted"))
    end

    it "says that a peptide absent from the database cannot be identified" do
      result = run(:database, { proteome: reference_file, alleles: allele_file })
      expect(result.notes.join(" ")).to include("cannot be identified")
    end

    it "treats a database holding the patient's alleles as their own data" do
      patient = write("patient.fasta", ">HBB_maternal\nMVHLTPEEKSAV\n")
      result = run(:database, { proteome: reference_file, patient_alleles: patient })
      expect(result.notes.join(" ")).to include("local project store")
    end

    it "gives the checksum the record has to name again" do
      result = run(:database, { proteome: reference_file, alleles: allele_file })
      expect(result.notes.join(" ")).to match(/sha256 [0-9a-f]{64}/)
    end

    it "writes the file where the user asked for one" do
      path = File.join(scratch, "variants.fasta")
      run(:database, { proteome: reference_file, alleles: allele_file, database: path })
      expect(File.read(path)).to include(">rbb|predicted|HBB_allele_1")
    end
  end

  describe "the epigenetics workflow window" do
    it "shows the decisions beside what is still needed" do
      expect(run(:methylome, { workflow: "peaks" }).rows.map(&:first).uniq)
        .to contain_exactly("decision", "still needed")
    end

    it "says these files are a workflow and not a run" do
      expect(run(:methylome, {}).notes.join(" ")).to include("not a run")
    end

    it "names the licensed program of a long-read workflow in the notes" do
      expect(run(:methylome, { workflow: "long_read_methylation" }).notes.join(" "))
        .to include("ONT Public License")
    end
  end

  describe "the proteomics route window" do
    it "offers only the open search programs by default" do
      rows = run(:spectra, {}).rows.select { |row| row.first == "search" }
      expect(rows.map { |row| row[1] }).to contain_exactly("Comet", "Sage")
    end

    it "names a licensed program where the user said they licensed it, and says why" do
      result = run(:spectra, { acquisition: "dda", licensed: %w[msfragger] })
      expect(result.rows.map { |row| row[1] }).to include("MSFragger")
      expect(result.notes.join(" ")).to include("because you said you have licensed it")
    end

    it "says DIA has no open analyser in this list" do
      expect(run(:spectra, { acquisition: "dia" }).notes.join(" "))
        .to include("no open analyser")
    end

    it "shows the false discovery rate at every level the claim rests on" do
      rows = run(:spectra, {}).rows.select { |row| row.first == "false discovery" }
      expect(rows.map { |row| row[1] }).to eq(%w[psm peptide protein])
    end
  end

  describe "the record window" do
    it "says the record is incomplete while anything is missing" do
      expect(run(:provenance, {}).title).to include("incomplete")
    end

    it "reports an image named by tag as not pinned" do
      result = run(:provenance, { images: { "comet" => "quay.io/comet:latest" } })
      expect(result.rows.map { |row| row[1] }).to include("not pinned")
      expect(result.title).to include("not pinned")
    end

    it "says that an image named by tag can move under the record" do
      expect(run(:provenance, { images: { "comet" => "quay.io/comet:latest" } })
               .notes.join(" ")).to include("can be moved to another image")
    end
  end

  describe "what no window here says" do
    def every_text
      [run(:tools, {}), run(:methylome, {}), run(:spectra, {}), run(:provenance, {}),
       run(:database, { proteome: reference_file, alleles: allele_file })]
        .flat_map { |result| [result.title] + result.notes }
    end

    it "never claims a pipeline was run" do
      expect(every_text.join(" ")).not_to match(/we ran|has been run|results show/i)
    end

    it "never offers to send the database anywhere" do
      expect(every_text.join(" ")).not_to match(/upload|send it to|our server/i)
    end
  end
end
