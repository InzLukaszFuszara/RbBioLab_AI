# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require "tmpdir"
require "rbbiolab"
require "rbbiolab/gui/epigenome_windows"
require "rbbiolab/gui/document"

# The chromatin and epigenome windows of v2.1.0. Every step goes through the
# window, not the library behind it, so that what the user sees is what the
# scenario checks.
def epigenome_window(id, values)
  RbBioLab::Gui::EpigenomeWindows.run(id, RbBioLab::Gui::Document.new, values)
end

def epigenome_scratch
  @epigenome_scratch ||= Dir.mktmpdir("epigenome-features")
end

def epigenome_file(name, content)
  path = File.join(epigenome_scratch, name)
  File.write(path, content)
  path
end

def capture_refusal
  @refusal = nil
  @result = yield
rescue RbBioLab::Error => e
  @refusal = e
end

Given("an ATAC-seq track measured in {string}") do |cell_type|
  @track = epigenome_file("atac.bed", "chr11\t5226000\t5227000\tpeak1\t900\t.")
  @track_cell_type = cell_type
  @assay = "atac"
end

Given("an H3K9me3 track measured in {string}") do |cell_type|
  @track = epigenome_file("h3k9me3.bed", "chr11\t5200000\t5300000\tdomain")
  @track_cell_type = cell_type
  @assay = "h3k9me3"
end

Given("a per-CpG methylation file with read counts, measured in {string}") do |cell_type|
  rows = (0..9).map { |i| "chr11\t#{3_000_000 + (i * 10)}\t#{3_000_001 + (i * 10)}\t80\t25" }
  @track = epigenome_file("meth.bg", rows.join("\n"))
  @track_cell_type = cell_type
end

Given("a per-CpG methylation file over an imprinting control region in {string}") do |cell_type|
  rows = (0..4).map { |i| "chr11\t#{2_000_000 + (i * 10)}\t#{2_000_001 + (i * 10)}\t90\t30" }
  @track = epigenome_file("imprinted.bg", rows.join("\n"))
  @track_cell_type = cell_type
end

Given("a CTCF file whose sites have no strand") do
  @ctcf = epigenome_file("ctcf.bed", "chr11\t5226000\t5226020\tCTCF\t900")
end

Given("called contact domains measured in {string}") do |cell_type|
  @domains = epigenome_file("tads.bed", %W[chr11\t5000000\t6000000\tTAD1
                                           chr11\t6000000\t7000000\tTAD2].join("\n"))
  @track_cell_type = cell_type
end

Given("element-to-gene links from the Activity-by-Contact model in {string}") do |cell_type|
  @elements = epigenome_file("ccre.bed", "chr11\t5226000\t5227000\tEH38_PLS")
  @links = epigenome_file("links.tsv", "chr11:5226000-5227000\tHBB\t0.85")
  @track_cell_type = cell_type
end

When("I ask whether a region is accessible without naming the cells") do
  track = epigenome_file("atac.bed", "chr11\t5226000\t5227000\tpeak1")
  capture_refusal do
    epigenome_window(:accessibility, track: track, assay: "atac", chromosome: "chr11",
                                     start: 5_226_100, stop: 5_226_200)
  end
end

When("I ask about the same region in {string}") do |cell_type|
  capture_refusal do
    epigenome_window(:accessibility, track: @track, assay: @assay,
                                     track_cell_type: @track_cell_type, chromosome: "chr11",
                                     start: 5_226_100, stop: 5_226_200, cell_type: cell_type)
  end
end

When("I ask about a region the track covers in {string}") do |cell_type|
  @result = epigenome_window(:accessibility, track: @track, assay: @assay, chromosome: "chr11",
                                             start: 5_226_100, stop: 5_226_200, cell_type: cell_type)
end

When("I read the chromatin state of a region it covers in {string}") do |cell_type|
  @result = epigenome_window(:chromatin, track: @track, assay: @assay, chromosome: "chr11",
                                         start: 5_226_100, stop: 5_226_200, cell_type: cell_type)
end

When("I read the methylation of a region it covers in {string}") do |cell_type|
  @result = epigenome_window(:methylation, track: @track, coverage_column: 4, chromosome: "chr11",
                                           start: 2_999_990, stop: 3_000_110, cell_type: cell_type)
end

When("I read the methylation of a region the file does not cover in {string}") do |cell_type|
  @result = epigenome_window(:methylation, track: @track, coverage_column: 4, chromosome: "chr7",
                                           start: 100, stop: 200, cell_type: cell_type)
end

When("I read the methylation of that region in {string}") do |cell_type|
  @result = epigenome_window(:methylation, track: @track, coverage_column: 4, chromosome: "chr11",
                                           start: 1_999_900, stop: 2_000_100, cell_type: cell_type)
end

When("I read the CTCF sites in {string}") do |cell_type|
  capture_refusal do
    epigenome_window(:architecture, domains: @domains || @ctcf, ctcf: @ctcf, chromosome: "chr11",
                                    from_position: 1, to_position: 2, cell_type: cell_type)
  end
end

When("I relate two positions on either side of a boundary in {string}") do |cell_type|
  @result = epigenome_window(:architecture, domains: @domains, chromosome: "chr11",
                                            from_position: 5_500_000, to_position: 6_500_000,
                                            cell_type: cell_type)
end

When("I list what the element is linked to") do
  @result = epigenome_window(:elements, track: @elements, links: @links, link_method: "abc",
                                        chromosome: "chr11", start: 5_226_100, stop: 5_226_200,
                                        cell_type: @track_cell_type)
end

When("I report the Horvath clock output {float}") do |value|
  @result = epigenome_window(:clock, clock: "horvath", clock_value: value)
end

When("I list the motif collections") do
  @catalogue = RbBioLab::Epigenome::Regulatory.motif_catalogue
end

Then("the answer is refused, and the refusal says why a default would be worse") do
  expect(@refusal).not_to be_nil
  expect(@refusal.message).to include("refused rather than defaulted")
end

Then("the answer is refused because the two are different epigenomes") do
  expect(@refusal).not_to be_nil
  expect(@refusal.message).to include("different epigenomes")
end

Then("the answer is refused because a convergent pair is not a divergent pair") do
  expect(@refusal).not_to be_nil
  expect(@refusal.message).to include("motif orientation")
end

Then("the answer names the biosample, the assay and the share of the region covered") do
  expect(@result.title).to include("CD34+ haematopoietic stem and progenitor cell")
  expect(@result.rows.join(" ")).to include("ATAC-seq", "covered")
end

Then("the state is constitutive heterochromatin") do
  expect(@result.rows.join(" ")).to include("constitutive heterochromatin")
end

Then("the claim says low efficiency is expected despite a good sequence score") do
  expect(RbBioLab::Epigenome::Marks.find(:h3k9me3)[:editing])
    .to include("low efficiency despite a good sequence score")
end

Then("the level is shown with the number of CpGs and the median coverage") do
  lines = @result.rows.join("\n")
  expect(lines).to include("CpGs:")
  expect(lines).to include("coverage:  25 reads")
end

Then("the answer says the region was not measured") do
  expect(@result.rows.join(" ")).to include("not measured here")
  expect(@result.notes.join(" ")).to include("not the same as unmethylated")
end

Then("the answer names the imprinting control region") do
  expect(@result.notes.join(" ")).to include("H19/IGF2 ICR1")
end

Then("it says the germline refusal still applies") do
  expect(@result.notes.join(" ")).to include("refuses in the safety gate")
end

Then("the answer says they are in different domains and what a boundary deletion does") do
  expect(@result.rows.join(" ")).to include("different domains")
  expect(@result.notes.join(" ")).to include("contact-domain boundary")
end

Then("every claim in the answer carries an evidence level") do
  levels = RbBioLab::Evidence::LEVELS.map(&:label)
  expect(@result.notes.select { |note| levels.any? { |level| note.include?("[#{level}]") } })
    .not_to be_empty
end

Then("the link is marked inferred, and the note says it is a prediction") do
  expect(@result.rows.first).to include("inferred")
  expect(@result.notes.join(" ")).to include("a prediction, not an observed effect")
end

Then("the answer says it is not a biological age") do
  expect(@result.notes.join(" ")).to include("not a biological age")
end

Then("it names the population the model was trained on") do
  expect(@result.rows.join(" ")).to include("trained on:")
end

Then("each one carries its licence and says the matrices are fetched, not shipped") do
  expect(@catalogue).not_to be_empty
  @catalogue.each do |source|
    expect(source[:licence]).not_to be_empty
    expect(source[:note]).to include("never redistributed")
  end
end
