# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require "tmpdir"
require "rbbiolab"
require "rbbiolab/gui/design_windows"
require "rbbiolab/gui/document"

# Chromatin-aware guide design, driven through the designer's own window so
# that what the user sees is what these scenarios check.
def chromatin_scratch
  @chromatin_scratch ||= Dir.mktmpdir("chromatin-guides")
end

def chromatin_file(name, content)
  path = File.join(chromatin_scratch, name)
  File.write(path, content)
  path
end

def guide_document
  @guide_document ||= begin
    document = RbBioLab::Gui::Document.new
    document.sequence = RbBioLab::Sequence.new("ACGTTGCAGGTTACCAGGTTGG" * 4, id: "locus")
    document
  end
end

def rank_candidates(cell_type)
  values = { accessibility: @accessibility, nucleosome: @nucleosome,
             methylation_track: @methylation, tracks: @marks,
             chromosome: "chr11", sequence_start: 5_101, top: 3 }.compact
  values[:cell_type] = cell_type if cell_type
  RbBioLab::Gui::DesignWindows.run(:find_guides, guide_document, values)
end

Given("an accessibility track and a sequence of candidates") do
  @accessibility = chromatin_file("atac.bed", "chr11\t5000\t6000\tpeak\t900\t.")
end

Given("an accessibility track that covers nothing at the target") do
  @accessibility = chromatin_file("atac.bed", "chr11\t90000\t91000\tpeak\t900\t.")
end

Given("an H3K9me3 domain over the target") do
  @marks = ["h3k9me3=#{chromatin_file("h3k9me3.bed", "chr11\t4000\t9000\tdomain")}"]
end

Given("a nucleosome call over the cut site") do
  @nucleosome = chromatin_file("mnase.bed", "chr11\t5100\t5247\tnuc1")
end

Given("a methylated CpG inside the protospacer") do
  @methylation = chromatin_file("meth.bg", "chr11\t5125\t5126\t90")
  @accessibility = chromatin_file("atac.bed", "chr11\t5000\t6000\tpeak\t900\t.")
end

When("I rank the candidates without naming the cells") do
  @refusal = nil
  @result = rank_candidates(nil)
rescue RbBioLab::Error => e
  @refusal = e
end

When("I rank the candidates in {string}") do |cell_type|
  @result = rank_candidates(cell_type)
end

Then("the designer refuses, and says why a default would be worse") do
  expect(@refusal).not_to be_nil
  expect(@refusal.message).to include("refused rather than defaulted")
end

Then("the table has a chromatin column beside the sequence score") do
  expect(@result.columns).to include("ON-TGT", "CHROMATIN")
  expect(@result.columns.index("CHROMATIN")).to be > @result.columns.index("ON-TGT")
end

Then("the cells the chromatin was read in are named") do
  expect(@result.notes.join(" ")).to include("Chromatin read in CD34+")
end

Then("every candidate is still in the table") do
  expect(@result.rows.length).to eq(3)
end

Then("each one carries the reason and the alternatives to try") do
  notes = @result.notes.join(" ")
  expect(notes).to include("closed chromatin")
  expect(notes).to include("try: move the target window")
end

Then("the flag says low efficiency is expected despite a good sequence score") do
  expect(@result.notes.join(" ")).to include("low efficiency despite a good sequence score")
end

Then("no efficiency in percent is given") do
  expect(@result.rows.flatten.join(" ")).not_to match(/\d+\s?% (efficiency|edited)/)
end

Then("the answer says how far the cut site is from the dyad") do
  expect(@result.notes.join(" ")).to include("inside a called nucleosome")
end

Then("the answer says SpCas9 is not blocked by CpG methylation") do
  expect(@result.notes.join(" ")).to include("not blocked by CpG methylation")
end

Then("it names cloning and the methylation-sensitive nucleases instead") do
  notes = @result.notes.join(" ")
  expect(notes).to include("methylation-sensitive restriction enzyme")
  expect(notes).to include("whose PAM recognition is methylation-sensitive")
end

Then("the notes say the term is a heuristic and not a predicted efficiency") do
  expect(@result.notes.join(" ")).to include("not a predicted editing efficiency")
end
