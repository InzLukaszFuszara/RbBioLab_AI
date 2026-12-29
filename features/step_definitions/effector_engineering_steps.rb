# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require "tmpdir"
require "rbbiolab"
require "rbbiolab/gui/engineering_windows"
require "rbbiolab/gui/document"

# Effector engineering, v2.6.0. Every step goes through the window, so a
# scenario that passes says the window does this and not only the library.
def engineering_window(id, values)
  RbBioLab::Gui::EngineeringWindows.run(id, RbBioLab::Gui::Document.new, values)
end

def engineering_scratch
  @engineering_scratch ||= Dir.mktmpdir("effector-engineering")
end

def engineering_file(name, content)
  path = File.join(engineering_scratch, name)
  File.write(path, content)
  path
end

def engineering_text
  result = @engineering_result
  ([result.title] + result.rows.flatten + Array(result.notes)).join(" ")
end

When("I list the domains an editor is built from") do
  @engineering_result = engineering_window(:domains, {})
end

When("I lay out a dCas9 fused to KRAB") do
  @engineering_result = engineering_window(:fusion, { nuclease: "dCas9", effector: "KRAB" })
end

When("I lay out a SpCas9 fused to VPR against an AAV") do
  @engineering_result = engineering_window(:fusion,
                                           { nuclease: "SpCas9", effector: "VPR",
                                             delivery: "aav" })
end

When("I split SpCas9 at residue {int}") do |position|
  @engineering_result = engineering_window(:split, { nuclease: "SpCas9", position: position })
end

When("I ask how to turn the editor off with a degron") do
  @engineering_result = engineering_window(:switches, { control_method: "dTAG", duration: 48 })
end

Given("a fusion sequence I wrote myself") do
  @engineering_residues = engineering_file("fusion.fa",
                                           ">fusion\nMKKRKVEEEDDDAAAGGSGGSIIILLLVVVFFFKKRRHH\n")
end

When("I ask what the sequence says about solubility") do
  @engineering_result = engineering_window(:solubility, { residues: @engineering_residues })
end

Given("a coding sequence with a donor consensus in it") do
  @engineering_coding = engineering_file("editor.fa",
                                         ">editor\nATGAAGCGTACCGCAGGTAAGTAGCAGATGGGTTAA\n")
end

When("I review the coding sequence") do
  @engineering_result = engineering_window(:coding, { coding: @engineering_coding })
end

Then("each domain carries its length, its source and its licence") do
  expect(@engineering_result.columns).to include("RESIDUES", "LICENCE")
  expect(engineering_text).to include("Addgene")
end

Then("no amino-acid sequence is shown") do
  expect(engineering_text).not_to match(/\b[ACDEFGHIKLMNPQRSTVWY]{30,}\b/)
end

Then("the answer says the sequence comes from my own file") do
  expect(engineering_text).to include("supply the sequence from your own file")
end

Then("the layout places a localisation signal at both termini") do
  expect(@engineering_result.title).to include("Bipartite SV40 nuclear-localisation signal–")
  expect(@engineering_result.title).to include("–Bipartite SV40 nuclear-localisation signal")
end

Then("the answer says that domain order changes activity") do
  expect(engineering_text).to include("Domain order changes activity")
end

Then("the answer says this is a layout and not an assembled construct") do
  expect(engineering_text).to include("not an assembled construct")
end

Then("the answer says it does not fit") do
  expect(engineering_text).to include("does not fit")
end

Then("the answer says what the promoter and the polyA take out of the budget") do
  expect(engineering_text).to include("promoter and a polyA take")
end

Then("the answer says the split falls inside the HNH domain") do
  expect(engineering_text).to include("inside the HNH domain")
end

Then("the answer says a split through a domain can give a protein that does not work") do
  expect(engineering_text).to include("reconstitute into a protein that does not work")
end

Then("the answer names the published split") do
  expect(engineering_text).to include("published")
end

Then("the answer says reconstitution is measured and not predicted") do
  expect(engineering_text).to include("measured, not predicted")
end

Then("the answer asks me to show the protein is gone") do
  expect(engineering_text).to include("protein is gone").or include("disappearance")
end

Then("the answer says a ligand withdrawn is not a protein degraded") do
  expect(engineering_text).to include("A ligand withdrawn is not a protein degraded")
end

Then("the answer gives an isoelectric point and a net charge") do
  expect(@engineering_result.title).to include("isoelectric point")
  expect(@engineering_result.title).to include("net charge")
end

Then("the answer says no folding free energy is calculated") do
  expect(engineering_text).to include("no ΔΔG is calculated")
end

Then("the answer says a motif match is not a splice site") do
  expect(engineering_text).to include("place to look, not a splice site")
end

Then("the answer says whether the protein survived the rewrite") do
  expect(@engineering_result.title).to match(/codon\(s\) changed|do not use this sequence/)
end
