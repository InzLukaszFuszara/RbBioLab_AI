# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require "tmpdir"
require "rbbiolab/gui/model_windows"
require "rbbiolab/gui/document"

EXAMPLE_STRUCTURE = File.expand_path("../../examples/1A8O.pdb", __dir__)

def model_document
  @model_document ||= RbBioLab::Gui::Document.new
end

def model_window(id, values)
  RbBioLab::Gui::ModelWindows.run(id, model_document, values)
end

When("I read the example structure") do
  @result = model_window(:fetch_structure, file: EXAMPLE_STRUCTURE)
end

Then("the chains, residues and atoms are shown") do
  expect(@result.lines.join(" ")).to match(/Chains:.*\d+ residue\(s\), \d+ atom\(s\)/m)
end

Then("the next window works on the same model without reading it again") do
  expect(model_document.structure).not_to be_nil
  expect(model_window(:secondary, {}).columns).to include("CHAIN")
end

When("I assign the secondary structure of the example structure") do
  @result = model_window(:secondary, file: EXAMPLE_STRUCTURE)
end

Then("the agreement with the recorded helices and strands is shown") do
  expect(@result.notes.join(" ")).to match(/recorded, \d+ assigned/)
end

When("I fold {string}") do |bases|
  @result = model_window(:mfe, spacer: bases)
end

Then("the dot-bracket line is as long as the sequence") do
  sequence, structure = @result.lines.join("\n").split("\n").first(2)
  expect(structure.length).to eq(sequence.length)
end

Then("it says the absolute energy is not a measurement") do
  expect(@result.notes.join(" ")).to match(/not a measurement|own loop/i)
end

When("I compute the duplex energy of {string}") do |spacer|
  @result = model_window(:hybridisation, spacer: spacer)
end

Then("it names the RNA:DNA parameters and warns off the DNA:DNA ones") do
  expect(@result.lines.join(" ")).to include("RNA:DNA heteroduplex")
  expect(@result.notes.join(" ")).to include("DNA:DNA table")
end

When("I prepare a GROMACS run from the example structure") do
  @directory = Dir.mktmpdir
  @result = model_window(:dynamics, file: EXAMPLE_STRUCTURE, engine: "gromacs",
                                    output: @directory)
end

Then("the window writes the input files") do
  expect(Dir.children(@directory)).not_to be_empty
end

Then("the answer says nothing was simulated") do
  expect(@result.lines.join(" ")).to include("Simulated: nothing")
end

When("I ask kinetics for {string}") do |species|
  @result = model_window(:kinetics, species: species)
end

Then("the answer is a refusal") do
  expect(@result).to be_refusal
end
