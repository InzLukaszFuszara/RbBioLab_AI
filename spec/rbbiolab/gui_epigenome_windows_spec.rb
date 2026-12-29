# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require "spec_helper"
require "tmpdir"
require "rbbiolab"
require "rbbiolab/gui/epigenome_windows"
require "rbbiolab/gui/document"

# The windows of the Epigenome tab. The promises of this tab are checked in the
# window rather than only in the domain layer: the cell type is a required
# field everywhere a measurement is read, a clock is never shown as an age, and
# no field of any window could turn either rule off.
RSpec.describe RbBioLab::Gui::EpigenomeWindows do
  let(:document) { RbBioLab::Gui::Document.new }
  let(:scratch) { @scratch }

  around do |example|
    Dir.mktmpdir("epigenome-windows") do |dir|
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

  it "asks only for parameters the command line also takes" do
    described_class::ASKS.each do |id, asks|
      asks[:keys].each do |key|
        expect(RbBioLab::Parameters.key?(key)).to be(true), "#{id} asks for #{key}"
      end
    end
  end

  it "requires the cell type in every window that reads a measurement" do
    reading = described_class::ASKS.except(:biosamples, :cpg_islands, :clock)
    reading.each do |id, asks|
      expect(asks[:required]).to include(:cell_type), "#{id} does not require a cell type"
    end
  end

  it "offers no field that could turn a refusal off" do
    fields = described_class::ASKS.values.flat_map { |asks| asks[:keys] }.uniq
    expect(fields).not_to include(:germline, :override, :force, :biological_age, :age)
  end

  # A GTK dropdown has its first entry selected, so an optional choice field
  # answers for a user who never touched it. That is how the accessibility
  # window first came to say "measured in HEK293" when the user had said
  # nothing: the optional biosample field was a dropdown. Both optional
  # biosample fields are free text now, and this keeps them that way.
  it "offers no optional field that answers for the user" do
    described_class::ASKS.each do |id, asks|
      (asks[:keys] - asks[:required]).each do |key|
        parameter = RbBioLab::Parameters.fetch(key)
        next unless parameter[:kind] == :choice

        expect(parameter[:default]).not_to(be_nil, "#{id} offers #{key} as a dropdown with no " \
                                                   "default, so it answers on its own")
      end
    end
  end

  it "lists the biosamples with the caveat of each" do
    result = run(:biosamples, {})
    expect(result.rows.map(&:first)).to include(:hspc, :hek293)
    expect(result.notes.join(" ")).to include("transformed", "refused rather than defaulted")
  end

  it "refuses an accessibility query with no cell type" do
    path = write("atac.bed", "chr11\t5226000\t5227000\tpeak")
    expect do
      run(:accessibility, { track: path, chromosome: "chr11", start: 5_226_500, stop: 5_226_600 })
    end.to raise_error(RbBioLab::Error, /refused rather than defaulted/)
  end

  it "shows accessibility with the track's provenance beside it" do
    path = write("atac.bed", "chr11\t5226000\t5227000\tpeak")
    result = run(:accessibility, { track: path, assay: "atac", chromosome: "chr11",
                                   start: 5_226_500, stop: 5_226_600, cell_type: "hspc" })
    expect(result.title).to include("CD34+ haematopoietic stem and progenitor cell")
    expect(result.notes.join(" ")).to include("atac in CD34+")
  end

  it "shows every claim with its evidence level" do
    path = write("h3k9me3.bed", "chr11\t5226000\t5227000\tdomain")
    result = run(:chromatin, { track: path, assay: "h3k9me3", chromosome: "chr11",
                               start: 5_226_500, stop: 5_226_600, cell_type: "hspc" })
    expect(result.rows.join(" ")).to include("constitutive heterochromatin")
    expect(result.notes.join(" ")).to include("[published and replicated]")
  end

  it "keeps the coverage with a methylation level" do
    path = write("meth.bg", (0..4).map { |i| "chr11\t#{3_000_000 + i}\t#{3_000_001 + i}\t80\t25" }.join("\n"))
    result = run(:methylation, { track: path, coverage_column: 4, chromosome: "chr11",
                                 start: 2_999_990, stop: 3_000_010, cell_type: "hepatocyte" })
    expect(result.rows.join("\n")).to include("coverage:  25 reads")
  end

  it "flags an imprinting control region in the window, not only in the library" do
    path = write("meth.bg", "chr11\t2000000\t2000001\t90\t30")
    result = run(:methylation, { track: path, chromosome: "chr11", start: 1_999_900,
                                 stop: 2_000_100, cell_type: "hspc" })
    expect(result.notes.join(" ")).to include("imprinting control region", "refuses in the safety gate")
  end

  it "reports a clock as the model's output and says what it is not" do
    result = run(:clock, { clock: "phenoage", clock_value: 51.3 })
    expect(result.title).to include("the model's output")
    expect(result.notes.join(" ")).to include("not a biological age")
    expect(result.title).not_to include("biological age:")
  end

  it "finds the CpG islands of the open sequence" do
    path = write("island.fa", ">island\n#{"CGCGCGGCGCGCCGCGCGGCGCGC" * 15}\n")
    result = run(:cpg_islands, { fasta: path })
    expect(result.rows.length).to eq(1)
    expect(result.notes.join(" ")).to include("Gardiner-Garden")
  end

  it "says which link method stands behind each element-to-gene link" do
    elements = write("ccre.bed", "chr11\t5226000\t5227000\tEH38_PLS")
    links = write("links.tsv", "chr11:5226000-5227000\tHBB\t0.8")
    result = run(:elements, { track: elements, links: links, link_method: "abc",
                              chromosome: "chr11", start: 5_226_100, stop: 5_226_200,
                              cell_type: "k562" })
    expect(result.rows.first).to include("Activity-by-Contact", "inferred")
    expect(result.notes.join(" ")).to include("a prediction, not an observed effect")
  end

  it "runs every window it declares" do
    described_class::ASKS.each_key do |id|
      expect(described_class).to be_runs(id)
      expect(described_class.label(id)).not_to be_empty
      expect(described_class.form(id, document)).to respond_to(:fields)
    end
  end
end
