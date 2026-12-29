# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require "rbbiolab/cli"
require "rbbiolab/gui/windows"
require "rbbiolab/gui/shortcuts"

When("I press every command of the ribbon") do
  @window ||= RecordingWindow.new
  @responses = RbBioLab::Gui::Ribbon.commands.to_h do |command|
    [command[:id], RbBioLab::Gui::Commands.run(@window, command)]
  end
end

Then("every one of them carries out its work or asks for what it needs") do
  silent = @responses.select { |_, response| response.nil? || response.text.to_s.strip.empty? }
  expect(silent.keys).to be_empty
end

Then("none of them tells me to use the command line instead") do
  sent_away = @responses.select do |_, response|
    response.text.to_s.match?(/rbbiolab [a-z_]+ --|use the command line/i)
  end
  expect(sent_away.keys).to be_empty
  expect(RbBioLab::Gui::Commands::NEEDS).to be_empty
end

Then("each command the CLI understands is carried out by one window") do
  covered = RbBioLab::Gui::Windows::COVERS.values.flatten
  expect(RbBioLab::CLI::COMMANDS - covered - RbBioLab::Gui::Windows::FRONT_END_ONLY).to be_empty
  expect(covered.tally.select { |_, times| times > 1 }).to be_empty
end

Then("only {string} and {string} belong to the front end itself") do |first, second|
  expect(RbBioLab::Gui::Windows::FRONT_END_ONLY).to contain_exactly(first, second)
end

When("I search the commands for {string}") do |text|
  @matches = RbBioLab::Gui::Shortcuts.matches(text)
end

Then("the off-target scanner is offered") do
  expect(@matches.map { |command| command[:id] }).to include(:scan_offtargets)
end

Then("it answers without asking me for anything") do
  expect(@response.kind).to eq(:shown)
  expect(@response.text).not_to include("press Run")
end
