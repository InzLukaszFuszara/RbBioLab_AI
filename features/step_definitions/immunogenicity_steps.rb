# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require "tmpdir"
require "rbbiolab"
require "rbbiolab/gui/immunity_windows"
require "rbbiolab/gui/document"

# Immunogenicity, v2.8.0. Every step goes through the window.
def immunity_window(id, values)
  RbBioLab::Gui::ImmunityWindows.run(id, RbBioLab::Gui::Document.new, values)
end

def immunity_scratch
  @immunity_scratch ||= Dir.mktmpdir("immunogenicity")
end

def immunity_file(name, content)
  path = File.join(immunity_scratch, name)
  File.write(path, content)
  path
end

def immunity_text
  result = @immunity_result
  ([result.title] + result.rows.flatten + Array(result.notes)).join(" ")
end

Given("the editor's protein sequence from my own file") do
  @immunity_protein = immunity_file("editor.fa", ">editor\nMKRTADGSEFCPGIIILLLVVVFFFKKRRHH\n")
end

When("I ask for its epitope map") do
  @immunity_result = immunity_window(:epitopes, { residues: @immunity_protein })
end

When("I ask what the population already carries against SpCas9") do
  @immunity_result = immunity_window(:immunity, { antigen: "SpCas9" })
end

Given("an edited product and a reference proteome I downloaded") do
  @immunity_edited = immunity_file("edited.fa", ">edited\nMKRTADGSEFQQWWYYRRTT\n")
  @immunity_proteome = immunity_file("proteome.fa", ">ref\nMKRTADGSEFESPKKKRKV\n")
end

When("I ask which peptides are novel") do
  @immunity_result = immunity_window(:neoantigens,
                                     { residues: @immunity_edited,
                                       proteome: @immunity_proteome, junction: 11 })
end

When("I ask how to remove one of its epitopes") do
  @immunity_result = immunity_window(:deimmunise,
                                     { residues: @immunity_protein, epitope: "FCPGIIILL" })
end

When("I read a ligandome result that is missing one predicted peptide") do
  @immunity_result = immunity_window(:ligandome,
                                     { presented: ["KRTADGSEF"],
                                       intended: %w[KRTADGSEF MISSINGPEP] })
end

Then("the answer says no predictor is installed") do
  expect(@immunity_result.title).to include("no predictor installed")
end

Then("the answer names MHCflurry as Apache-2.0 and NetMHCpan as not redistributable") do
  expect(immunity_text).to include("Apache-2.0")
  expect(immunity_text).to include("cannot be redistributed")
end

Then("the answer says a peptide is not an epitope") do
  expect(immunity_text).to include("A peptide is not an epitope")
end

Then("the published figures are shown with the assay that produced each") do
  expect(@immunity_result.columns).to include("ASSAY", "STUDY")
  expect(@immunity_result.rows.length).to be >= 2
end

Then("the answer says the figures disagree") do
  expect(immunity_text).to include("differ by more than threefold")
end

Then("the answer says this is not an eligibility rule") do
  expect(immunity_text).to include("not an eligibility rule")
end

Then("the peptides spanning the junction are marked") do
  expect(@immunity_result.rows.flatten).to include("spans the junction")
end

Then("the answer says a sequence the body never made has no tolerance against it") do
  expect(immunity_text).to include("cannot have been used to delete the T cells")
end

Then("the substitutions are listed with what each does to the protein") do
  expect(@immunity_result.columns).to include("pI_SHIFT", "HYDROPHOBIC_WINDOWS")
end

Then("the answer says none of them has been applied") do
  expect(@immunity_result.title).to include("none applied")
end

Then("the answer says epitope removal and function pull against each other") do
  expect(immunity_text).to include("pull in opposite directions")
end

Then("the answer says it was not found rather than that it was not presented") do
  expect(@immunity_result.rows.flatten).to include("not found")
  expect(immunity_text).to include("not evidence that it was not presented")
end

Then("the answer says what would be needed to settle it") do
  expect(immunity_text).to include("heavy-labelled synthetic spike")
end
