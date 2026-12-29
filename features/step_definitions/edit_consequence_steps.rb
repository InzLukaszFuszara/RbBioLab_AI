# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require "tmpdir"
require "rbbiolab"
require "rbbiolab/gui/consequence_windows"
require "rbbiolab/gui/document"

# What an edit leaves behind, v2.7.0. Every step goes through the window.
def consequence_window(id, values)
  RbBioLab::Gui::ConsequenceWindows.run(id, RbBioLab::Gui::Document.new, values)
end

def consequence_scratch
  @consequence_scratch ||= Dir.mktmpdir("edit-consequence")
end

def consequence_file(name, content)
  path = File.join(consequence_scratch, name)
  File.write(path, content)
  path
end

def consequence_text
  result = @consequence_result
  ([result.title] + result.rows.flatten + Array(result.notes)).join(" ")
end

Given("an allele whose stop codon sits in the last exon") do
  @consequence_allele = consequence_file("allele.fa", ">a\nATG#{"AAG" * 100}TAA\n")
  @consequence_junctions = [60]
end

When("I ask what the transcript comes to") do
  @consequence_result = consequence_window(:transcript,
                                           { allele: @consequence_allele,
                                             junctions: @consequence_junctions })
end

Given("a product that keeps its binding domain and has lost its catalytic one") do
  @consequence_domains = consequence_file("domains.csv",
                                          "coiled-coil,oligomerisation,10,120\n" \
                                          "DNA-binding,binding,150,300\n" \
                                          "kinase,catalytic,500,780\n")
end

When("I ask what survives") do
  @consequence_result = consequence_window(:truncation,
                                           { residues_kept: 400,
                                             protein_domains: @consequence_domains })
end

Given("a base editor window holding a bystander that makes a stop codon") do
  @consequence_allele = consequence_file("cds.fa", ">a\nATGCAACGGTAA\n")
end

When("I classify the window") do
  @consequence_result = consequence_window(:bystanders,
                                           { allele: @consequence_allele, edits: ["4:T"] })
end

Given("an edit that touches an imprinting control region") do
  @consequence_region = consequence_file("region.fa", ">r\n#{"CG" * 200}\n")
end

When("I ask what the edit disturbs besides the protein") do
  @consequence_result = consequence_window(:regulation,
                                           { fasta: @consequence_region, chromosome: "chr11",
                                             start: 1_999_500, stop: 2_000_500 })
end

When("I ask what a CAG cassette in a closed region risks") do
  @consequence_result = consequence_window(:silencing,
                                           { site: "heterochromatin", promoter: "CAG" })
end

Given("a cut site in a coding sequence") do
  bases = (%w[A C G T] * 160).shuffle(random: Random.new(5)).join
  @consequence_gene = consequence_file("gene.fa", ">g\nATG#{bases}TAA\n")
end

When("I rank the repair products by what they leave behind") do
  @consequence_result = consequence_window(:alleles,
                                           { fasta: @consequence_gene, cut_site: 300,
                                             junctions: [100, 500], top: 4 })
end

Then("the answer says the transcript escapes decay") do
  expect(@consequence_result.title).to include("escapes decay")
end

Then("the answer says a shortened protein is not the same as no protein") do
  expect(consequence_text).to include("not the same as no protein")
end

Then("the answer says decay here is a rule and not a measurement") do
  expect(consequence_text).to include("not a measurement")
end

Then("the answer says a dominant-negative is in play") do
  expect(@consequence_result.title).to include("dominant-negative is in play")
end

Then("the answer says a good knockout score may be the wrong answer here") do
  expect(consequence_text).to include("a good knockout score may be the wrong answer")
end

Then("the answer gives no probability of interference") do
  expect(consequence_text).not_to match(/\d+\s*%\s*(chance|probability|risk)/)
  expect(consequence_text).to include("measured, not predicted")
end

Then("the answer says the bystander is a reason to reject the design") do
  expect(@consequence_result.title).to include("reasons to reject")
end

Then("the answer says an editing window is not an editing rate") do
  expect(consequence_text).to include("where a base can be changed, not how often")
end

Then("the warning names which parental allele carries the mark") do
  expect(consequence_text).to include("allele carries the mark")
end

Then("the answer asks me to phase the alleles") do
  expect(consequence_text).to include("Phase the alleles")
end

Then("the answer says no probability of silencing can be given") do
  expect(consequence_text).to include("No probability of silencing is given here")
end

Then("the answer says CAG was reported to silence in vivo") do
  expect(consequence_text).to include("reported to silence in vivo")
end

Then("the answer asks for expression per cell rather than a pool average") do
  expect(consequence_text).to include("per cell")
end

Then("both the frequency ranking and the consequence ranking are shown") do
  expect(@consequence_result.rows.map(&:first).uniq)
    .to contain_exactly("frequency", "consequence")
end

Then("the answer says the two rankings disagree") do
  expect(consequence_text).to include("Two rankings are shown and they disagree")
end
