# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require "rbbiolab/gui/delivery_windows"
require "rbbiolab/gui/document"

def delivery_window(id, values)
  RbBioLab::Gui::DeliveryWindows.run(id, RbBioLab::Gui::Document.new, values)
end

When("I plan an {string} payload") do |payload|
  @result = delivery_window(:payload, payload: payload)
end

Then("it says how long it persists and what it risks integrating") do
  expect(@result.lines.join(" ")).to include("Persistence", "Integration risk")
end

When("I plan an AAV for {string} with a {int} bp cargo") do |tissue, cargo|
  @result = delivery_window(:aav, tissue: tissue, cargo: cargo)
end

Then("it names a strategy and how many vectors it takes") do
  expect(@result.lines.join(" ")).to match(/Strategy: \w+ in \d+ vector/)
end

When("I ask the animal dose window for a dose for {string}") do |species|
  @result = delivery_window(:animal_dose, species: species)
end

Then("the answer is a refusal, and it says no dose is calculated for a person") do
  expect(@result).to be_refusal
  expect(@result.lines.join(" ")).to include("does not calculate a dose for a person")
end

Then("the refusal is the answer itself, not a dialog that can be dismissed") do
  expect(@result.kind).to eq(:refusal)
end

Then("{string}, {string} and {string} are refused in the same words") do |one, two, three|
  [one, two, three].each do |name|
    result = delivery_window(:animal_dose, species: name)
    expect(result).to be_refusal
    expect(result.lines.join(" ")).to include("does not calculate a dose for a person")
  end
end

When("I ask the animal dose window for a {float} kg {string}") do |weight, species|
  @result = delivery_window(:animal_dose, species: species, weight: weight)
end

Then("the dose is given for that one animal") do
  expect(@result).not_to be_refusal
  expect(@result.lines.join(" ")).to match(/Total: \d/)
end

When("I ask where {string} went in a {string}") do |serotype, species|
  @result = delivery_window(:biodistribution, serotype: serotype, species: species)
end

Then("the tissues are ranked and the study is cited") do
  expect(@result.columns.first).to eq("RANK")
  expect(@result.notes.join(" ")).to include("Source:")
end

When("I ask for the regulatory path in {string}") do |jurisdiction|
  @result = delivery_window(:regulatory_path, jurisdiction: jurisdiction)
end

Then("the answer says it is not legal advice") do
  expect(@result.notes.join(" ")).to include("not legal advice")
end
