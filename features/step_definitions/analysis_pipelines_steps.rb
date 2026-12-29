# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require "tmpdir"
require "rbbiolab"
require "rbbiolab/gui/analysis_windows"
require "rbbiolab/gui/document"

# Analysis pipelines, v2.10.0. Every step goes through the window.
def analysis_window(id, values)
  RbBioLab::Gui::AnalysisWindows.run(id, RbBioLab::Gui::Document.new, values)
end

def analysis_scratch
  @analysis_scratch ||= Dir.mktmpdir("analysis")
end

def analysis_file(name, content)
  path = File.join(analysis_scratch, name)
  File.write(path, content)
  path
end

def analysis_text
  result = @analysis_result
  ([result.title] + result.rows.flatten + Array(result.notes)).join(" ")
end

def analysis_reference
  analysis_file("reference.fasta",
                ">sp|P68871|HBB_HUMAN haemoglobin beta\nMVHLTPEEKSAVTALWGK\n")
end

def analysis_alleles
  analysis_file("alleles.fasta", ">HBB_allele_1\nATGGTGCATCTGACTCCTGAGGAGAAGTAA\n")
end

Given("a reference proteome I downloaded and the predicted edit products") do
  @analysis_values = { proteome: analysis_reference, alleles: analysis_alleles }
end

Given("a reference proteome I downloaded and the patient's own alleles") do
  patient = analysis_file("patient.fasta", ">HBB_maternal\nMVHLTPEEKSAVT\n")
  @analysis_values = { proteome: analysis_reference, patient_alleles: patient }
end

Given("the predicted edit products and no reference proteome") do
  @analysis_values = { alleles: analysis_alleles }
end

When("I build the search database") do
  @analysis_result = analysis_window(:database, @analysis_values)
end

When("I ask for the proteomics route for data-dependent acquisition") do
  @analysis_result = analysis_window(:spectra, { acquisition: "dda" })
end

When("I ask for that route and say I have licensed MSFragger") do
  @analysis_result = analysis_window(:spectra, { acquisition: "dda", licensed: %w[msfragger] })
end

When("I ask for the peaks workflow") do
  @analysis_result = analysis_window(:methylome, { workflow: "peaks" })
end

When("I check a run record whose container is named by tag") do
  @analysis_result = analysis_window(:provenance,
                                     { images: { "comet" => "quay.io/comet:latest" } })
end

Then("the answer says a peptide absent from the database cannot be identified") do
  expect(analysis_text).to include("cannot be identified")
end

Then("the variant sequences are listed with where each came from") do
  column = @analysis_result.columns.index("PROVENANCE")
  expect(@analysis_result.rows.map { |row| row[column] }).to all(match(/\S/))
end

Then("the answer gives the checksum the record has to name") do
  expect(analysis_text).to match(/sha256 [0-9a-f]{64}/)
end

Then("the answer says it stays in the local project store") do
  expect(analysis_text).to include("local project store")
end

Then("the answer says every spectrum would be assigned to a variant") do
  expect(analysis_text).to include("assigns every spectrum to a variant")
end

Then("only Comet and Sage are offered for the search") do
  search = @analysis_result.rows.select { |row| row.first == "search" }
  expect(search.map { |row| row[1] }).to contain_exactly("Comet", "Sage")
end

Then("the false discovery rate is controlled at three levels") do
  levels = @analysis_result.rows.select { |row| row.first == "false discovery" }
  expect(levels.length).to eq(3)
end

Then("MSFragger is in the route") do
  expect(@analysis_result.rows.map { |row| row[1] }).to include("MSFragger")
end

Then("the answer says it is there because I said I licensed it") do
  expect(analysis_text).to include("because you said you have licensed it")
end

Then("the normalisation is listed as a decision rather than a default") do
  decisions = @analysis_result.rows.select { |row| row.first == "decision" }
  expect(decisions.map(&:last).join(" ")).to include("normalisation")
end

Then("the answer says these files are a workflow and not a run") do
  expect(analysis_text).to include("not a run")
end

Then("the record is reported as incomplete") do
  expect(@analysis_result.title).to include("incomplete")
end

Then("the answer says the tag can be moved after the run") do
  expect(analysis_text).to include("can be moved to another image after the run")
end
