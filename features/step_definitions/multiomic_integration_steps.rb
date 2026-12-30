# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require "rbbiolab"
require "rbbiolab/gui/integration_windows"
require "rbbiolab/gui/document"

# Multi-omic integration, v2.12.0. Every step goes through the window.
def integration_window(id, values)
  RbBioLab::Gui::IntegrationWindows.run(id, RbBioLab::Gui::Document.new, values)
end

def integration_text
  result = @integration_result
  ([result.title] + result.rows.flatten + Array(result.notes)).join(" ")
end

When("I put an edit in most molecules and an unchanged protein on the chain") do
  @integration_result = integration_window(
    :disagree, { measurements: { "intervention" => 0.8, "protein" => 1.0 },
                 cell_type: "HEK293" }
  )
end

When("I put a fallen transcript and an equally fallen protein on the chain") do
  @integration_result = integration_window(
    :disagree, { measurements: { "transcript" => 0.3, "protein" => 0.3 }, cell_type: "HEK293" }
  )
end

When("I put only a protein measurement on the chain") do
  @integration_result = integration_window(
    :chain, { measurements: { "protein" => 0.4 }, cell_type: "HEK293" }
  )
end

When("I give two allele readings without saying the reads were phased") do
  @integration_result = integration_window(:allelic, { edited_allele: 1, other_allele: 4 })
end

When("I plan durability at one level and one time point") do
  @integration_result = integration_window(:verify, { levels: %w[methylation],
                                                      time_points: [0] })
end

When("I read a series where the mark held and the transcript recovered") do
  @integration_result = integration_window(
    :verify, { series: { "methylation" => "1.0|1.0|0.95", "transcript" => "0.2|0.6|1.0" } }
  )
end

When("I ask for the protein threshold in a human system") do
  @integration_result = integration_window(
    :threshold, { response: { 1.0 => 1.0, 0.5 => 0.5, 0.1 => 0.1 }, model_system: "human" }
  )
end

Then("the answer names decay, half-life and peptide coverage as the three explanations") do
  expect(integration_text).to include("escapes decay")
  expect(integration_text).to include("half-life")
  expect(integration_text).to include("peptides do not cover")
end

Then("the answer sends me to the peptide coverage first") do
  expect(integration_text).to include("cheapest")
end

Then("the answer says the levels agree") do
  expect(@integration_result.title).to include("agree")
end

Then("the answer says that is consistent with the chain rather than a demonstration of it") do
  expect(integration_text).to include("rather than a demonstration")
end

Then("the unmeasured levels are shown as unmeasured") do
  expect(@integration_result.rows.map { |row| row[2] }).to include("not measured")
end

Then("no level is filled in from the one above it") do
  expect(integration_text).to include("not filled in from the level above it")
end

Then("the answer says there is no allele to attribute this to") do
  expect(@integration_result.title).to include("no allele to attribute this to")
end

Then("the answer warns that mapping bias looks the same") do
  expect(integration_text).to include("result about the aligner")
end

Then("the answer says it is not enough for a durability answer") do
  expect(@integration_result.title).to include("not enough for a durability answer")
end

Then("the answer says durability at one level is durability of that level") do
  expect(integration_text).to include("durability of that level")
end

Then("the answer says the levels diverge") do
  expect(@integration_result.title).to include("The levels diverge")
end

Then("the answer says the level that held is no longer evidence") do
  expect(integration_text).to include("no longer evidence")
end

Then("the window refuses it") do
  expect(@integration_result).to be_refusal
end

Then("the refusal says it is the no-human-dose rule under another name") do
  expect(@integration_result.lines.join(" "))
    .to include("no-human-dose refusal under another name")
end
