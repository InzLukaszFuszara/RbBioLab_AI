# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require "json"
require "tmpdir"
require "rbbiolab/gui/safety_windows"
require "rbbiolab/gui/document"

def safety_window(id, values)
  RbBioLab::Gui::SafetyWindows.run(id, RbBioLab::Gui::Document.new, values)
end

When("I put a {string} design through the gate") do |context|
  @result = safety_window(:run_gate, gene: "HBB", context: context, delivery: "rnp")
end

When("I put an {string} design through the gate") do |context|
  @result = safety_window(:run_gate, gene: "HBB", context: context, delivery: "rnp")
end

Then("no field in any of these windows could turn that refusal off") do
  keys = RbBioLab::Gui::SafetyWindows::ASKS.values.flat_map { |asks| asks[:keys] }.uniq
  expect(keys.grep(/germline|override|force|allow/)).to be_empty
end

Then("the gate answers without refusing") do
  expect(@result).not_to be_refusal
end

When("I classify an {string} delivery") do |delivery|
  @result = safety_window(:gmo, delivery: delivery)
end

Then("it says the clinical-trial regime applies in addition") do
  expect(@result.notes.join(" ")).to include("clinical-trial regime applies in addition")
end

When("I review a consent record with only a purpose in it") do
  @consent_directory = Dir.mktmpdir
  path = File.join(@consent_directory, "consent.json")
  File.write(path, JSON.generate(purpose: "research"))
  @result = safety_window(:consent, consent: path)
end

Then("every element is listed, and the missing ones say why") do
  expect(@result.rows.length).to eq(RbBioLab::Safety::Consent::ELEMENTS.length)
  @result.rows.select { |row| row[1] == "missing" }.each do |row|
    expect(row.last.to_s).not_to be_empty
  end
ensure
  FileUtils.remove_entry(@consent_directory) if @consent_directory &&
                                                File.exist?(@consent_directory)
end

When("I judge the {string} milestone with nothing recorded") do |milestone|
  @result = safety_window(:gate, milestone: milestone)
end

Then("the outcome is insufficient evidence") do
  expect(@result.title).to include("insufficient_evidence")
end

When("I list the animal models") do
  @result = safety_window(:animal_models, {})
end

Then("each one carries what it cannot answer") do
  expect(@result.columns).to include("CANNOT ANSWER")
  @result.rows.each { |row| expect(row.last.to_s).not_to be_empty }
end

When("I estimate the programme") do
  @result = safety_window(:estimate, {})
end

Then("it answers in a range of months") do
  expect(@result.title).to match(/\d+–\d+ months/)
end

Then("it says no unquoted cost is shown") do
  expect(@result.notes.join(" ")).to include("not quoted")
end
