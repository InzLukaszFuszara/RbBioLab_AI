# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require "tmpdir"
require "rbbiolab"
require "rbbiolab/gui/mark_windows"
require "rbbiolab/gui/document"

# Writing and erasing a mark, v2.4.0. Every step goes through the window rather
# than the library behind it, so that what the user sees is what is checked.
def mark_window(id, values)
  document = RbBioLab::Gui::Document.new
  document.sequence = @mark_sequence
  RbBioLab::Gui::MarkWindows.run(id, document, values)
end

def mark_scratch
  @mark_scratch ||= Dir.mktmpdir("mark-features")
end

def mark_file(name, content)
  path = File.join(mark_scratch, name)
  File.write(path, content)
  path
end

def mark_notes = Array(@mark_result&.notes).join(" ")

Given("a promoter sequence with a neighbouring gene 400 nt away in {string}") do |cell_type|
  srand(41)
  @mark_sequence = RbBioLab::Sequence.new(Array.new(2_000) { %w[A C G T].sample }.join,
                                          id: "promoter")
  @mark_genes = mark_file("genes.bed", "chr11\t17741000\t17741001\tMYOD1\t0\t+\n" \
                                       "chr11\t17741400\t17741401\tNEIGH\t0\t-\n")
  @mark_cell_type = cell_type
end

Given("a contact domain holding three genes in {string}") do |cell_type|
  @mark_domains = mark_file("dom.bed", "chr11\t17700000\t17800000\tTAD1\t0\t.\n")
  @mark_genes = mark_file("three.bed", "chr11\t17741000\t17741001\tMYOD1\t0\t+\n" \
                                       "chr11\t17741400\t17741401\tNEIGH\t0\t-\n" \
                                       "chr11\t17760000\t17760001\tTHIRD\t0\t+\n")
  @mark_cell_type = cell_type
end

Given("a reference sequence and a spacer in {string}") do |cell_type|
  srand(5)
  @mark_reference = mark_file("ref.fa",
                              ">ref\n#{Array.new(6_000) { %w[A C G T].sample }.join}\n")
  @mark_spacer = "GTTGGCCAATCTACTCCCAG"
  @mark_cell_type = cell_type
end

When("I list the writers and erasers") do
  @mark_result = mark_window(:writers, {})
end

When("I plan a methylation mark at the promoter") do
  @mark_refusal = nil
  @mark_result = mark_window(:mark, { writer: "CRISPRoff", cell_type: @mark_cell_type,
                                      gene: "MYOD1", chromosome: "chr11",
                                      sequence_start: 17_740_401, position: 17_741_001,
                                      genes: @mark_genes, top: 3 })
rescue RbBioLab::Error => e
  @mark_refusal = e
end

When("I ask what targeting the boundary means") do
  @mark_result = mark_window(:boundary, { domains: @mark_domains, genes: @mark_genes,
                                          chromosome: "chr11", position: 17_700_001,
                                          cell_type: @mark_cell_type })
end

When("I scan for the sites a dead Cas protein would bind") do
  @mark_result = mark_window(:binding, { spacer: @mark_spacer, reference: @mark_reference,
                                         cell_type: @mark_cell_type })
end

Then("each one says how long its effect was measured over") do
  expect(@mark_result.columns).to include("MEASURED-OVER")
  expect(@mark_result.rows.map(&:last)).to all(satisfy { |value| !value.to_s.empty? })
end

Then("nothing in the answer calls a silencing permanent") do
  expect(mark_notes).not_to match(/permanent|forever|irreversible/i)
  expect(mark_notes).to include("not as permanence")
end

Then("the answer says heritable means mitotic, not inherited by anyone's children") do
  expect(mark_notes).to include("mitotic")
  expect(mark_notes).to include("does not mean inherited by anyone's children")
end

Then("the neighbouring gene is listed as inside the intervention") do
  expect(mark_notes).to include("also inside: NEIGH")
end

Then("the answer says the spread is an estimate rather than a prediction") do
  expect(mark_notes).to include("the genes to measure, not as a prediction")
end

Then("the answer counts the CpGs in reach") do
  expect(@mark_result.title).to match(/\d+ CpG\(s\) in reach/)
end

Then("the number of sites the effect would need is marked as inferred") do
  expect(mark_notes).to match(/would carry the mark[^\[]*\[inferred\]/)
end

Then("every gene in the domain is listed") do
  expect(@mark_result.rows.map(&:first)).to include("MYOD1", "NEIGH", "THIRD")
end

Then("the answer says this is not a single-gene intervention") do
  expect(mark_notes).to include("not a single-gene intervention")
end

Then("the answer says a nuclease specificity score is the wrong model here") do
  expect(mark_notes).to include("the wrong model here")
end

Then("the answer says a count of sites is not a measurement of occupancy") do
  expect(mark_notes).to include("not a measurement of occupancy")
end

Then("the mark design is refused as germline editing") do
  expect(@mark_result).to be_refusal
  expect(@mark_result.lines.join(" ")).to match(/germline/i)
end
