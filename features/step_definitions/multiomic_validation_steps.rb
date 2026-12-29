# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require "tmpdir"
require "rbbiolab"
require "rbbiolab/gui/multiomic_windows"
require "rbbiolab/gui/document"

# Multi-omic validation, v2.9.0. Every step goes through the window.
def multiomic_window(id, values)
  RbBioLab::Gui::MultiomicWindows.run(id, RbBioLab::Gui::Document.new, values)
end

def multiomic_scratch
  @multiomic_scratch ||= Dir.mktmpdir("multiomic")
end

def multiomic_file(name, content)
  path = File.join(multiomic_scratch, name)
  File.write(path, content)
  path
end

def multiomic_text
  result = @multiomic_result
  ([result.title] + result.rows.flatten + Array(result.notes)).join(" ")
end

Given("a protein whose edited region has no lysine or arginine near it") do
  @multiomic_protein = multiomic_file(
    "protein.fa",
    ">edited\nMKRTADGSEKFESPKKRKVIIILLLVVVFFFQQQNNNWWWYYYSSSTTTGGGAAADDDEEEIIILLLVVV\n"
  )
end

When("I ask which assays this application knows") do
  @multiomic_result = multiomic_window(:assays, {})
end

When("I plan a validation with ATAC-seq and whole-genome bisulfite sequencing") do
  @multiomic_result = multiomic_window(:assays, { assays: %w[atac wgbs],
                                                  aim: "did the edit open the locus?" })
end

When("I plan the run that phases an edited allele with its methylation") do
  @multiomic_result = multiomic_window(:phasing, { locus: "HBB" })
end

When("I plan that run for an edit present in a twentieth of the cells") do
  @multiomic_result = multiomic_window(:phasing, { locus: "HBB", subclone: 0.05 })
end

When("I ask whether a tryptic assay would see the edit") do
  @multiomic_result = multiomic_window(:peptides, { residues: @multiomic_protein,
                                                    region: "40-55", protease: "trypsin" })
end

When("I read a bulk measurement of half") do
  @multiomic_result = multiomic_window(:mosaic, { mean: 0.5, readout: "methylation" })
end

Then("each assay says what it cannot settle") do
  column = @multiomic_result.columns.index("CANNOT_SETTLE")
  expect(@multiomic_result.rows.map { |row| row[column] }).to all(match(/\S/))
end

Then("each assay says how much material it needs") do
  column = @multiomic_result.columns.index("MATERIAL")
  expect(@multiomic_result.rows.map { |row| row[column] }).to all(match(/\S/))
end

Then("the answer says an assay's silence is not an answer") do
  expect(multiomic_text).to include("silence is not an answer")
end

Then("the answer names ChIP-seq against dCas9 as the direct map of binding") do
  expect(multiomic_text).to include("ChIP-seq against dCas9")
  expect(multiomic_text).to include("direct map")
end

Then("it says binding does not establish that the effect followed") do
  expect(multiomic_text).to match(/bound site with no\s+effect|caused the change/)
end

Then("the answer says a population mean hides a mosaic") do
  expect(multiomic_text).to include("hides a mosaic")
end

Then("the answer says short reads cannot phase an edit with its methylation") do
  expect(multiomic_text).to include("Short reads cannot phase")
end

Then("the coverage is counted per allele rather than per locus") do
  expect(multiomic_text).to include("per allele")
end

Then("the answer asks for more coverage at the locus") do
  expect(multiomic_text).to include("600x at the locus")
end

Then("the answer says sorting the cells first may be cheaper") do
  expect(multiomic_text).to include("cell-culture one")
end

Then("the answer says the assay would report both proteins identically") do
  expect(multiomic_text).to include("would report the edited and the unedited protein " \
                                    "identically")
end

Then("the answer offers a protease that would see the region") do
  expect(multiomic_text).to include("chymotrypsin would give")
end

Then("several distributions consistent with it are shown") do
  expect(@multiomic_result.rows.length).to be >= 3
end

Then("the answer says a mean is not a statement about any cell") do
  expect(multiomic_text).to include("not a statement about any cell")
end
