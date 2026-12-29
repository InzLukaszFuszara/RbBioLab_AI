# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require "rbbiolab/gui/commands"

Then("the ribbon has the tabs {string}") do |titles|
  labels = RbBioLab::Gui::Ribbon::TABS.map { |tab| tab[:label] }
  expect(labels).to eq(titles.split(", "))
end

Then("every ribbon tab has at least one group of commands") do
  RbBioLab::Gui::Ribbon::TABS.each do |tab|
    expect(tab[:groups]).not_to be_empty
    tab[:groups].each { |group| expect(group[:commands]).not_to be_empty }
  end
end

Then("every ribbon command names an action") do
  RbBioLab::Gui::Ribbon.commands.each do |command|
    expect(command[:action]).to match(/\Aapp\.[a-z0-9-]+\z/)
  end
end

Then("no ribbon command is disabled") do
  disabled = RbBioLab::Gui::Ribbon.commands.select { |c| c[:enabled] == false }
  expect(disabled.map { |c| c[:label] }).to be_empty
end

Then("the command {string} is enabled") do |label|
  command = RbBioLab::Gui::Ribbon.commands.find { |c| c[:label] == label }
  expect(command[:enabled]).not_to be(false)
end

# A window stand-in: these scenarios check what a command answers, with no
# display. That the button is connected to the command at all is checked by
# the ribbon-commands visual scenario, which presses the real widget.
class RecordingWindow
  attr_reader :reports, :sources, :projects

  def initialize
    @reports = []
    @sources = []
    @projects = []
  end

  def show_report(title, lines) = @reports << [title, Array(lines)]
  def show_sources(sources) = @sources = sources
  def open_project(project) = @projects << project
end

When("I press every command in the ribbon") do
  @window = RecordingWindow.new
  @responses = RbBioLab::Gui::Ribbon.commands.to_h do |command|
    [command[:id], RbBioLab::Gui::Commands.run(@window, command)]
  end
end

Then("every one of them answers something a person can act on") do
  silent = @responses.select { |_id, response| response.text.to_s.strip.empty? }
  expect(silent.keys).to be_empty
end

Then("the ones that cannot run yet name the command line that can") do
  waiting = @responses.reject { |_id, response| response.done? }
  expect(waiting).not_to be_empty
  waiting.each_value { |response| expect(response.text).to include("needs") }
  with_cli = waiting.count { |_id, response| response.text.include?("rbbiolab ") }
  expect(with_cli).to be > waiting.length / 2
end

When("I press the command {string}") do |label|
  @window ||= RecordingWindow.new
  command = RbBioLab::Gui::Ribbon.commands.find { |entry| entry[:label] == label }
  expect(command).not_to be_nil, "the ribbon has no command labelled #{label.inspect}"
  @response = RbBioLab::Gui::Commands.run(@window, command)
end

Then("it lists every reference source with its licence") do
  expect(@window.sources).to eq(RbBioLab::Data::Source.all)
  expect(@response.text).to include("restricted by their terms")
end

Then("it shows only what a published study measured, and nothing for a person") do
  _title, lines = @window.reports.last
  expect(lines).not_to be_empty
  expect(lines.join(" ")).not_to match(/human|patient/i)
  expect(@response.text).to include("No human figure is given")
end
