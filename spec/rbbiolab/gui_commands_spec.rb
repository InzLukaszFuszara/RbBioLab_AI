# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require "spec_helper"
require "rbbiolab/gui/commands"
require "rbbiolab/cli"

# The window these run against is a stand-in: the commands are checked here
# without a display, and the visual scenario presses the real buttons in a real
# window. Both are needed — this says what a command answers, that one says the
# button is connected to it at all.
class FakeWindow
  attr_reader :reports, :projects, :sources

  def initialize
    @reports = []
    @projects = []
    @sources = []
  end

  def show_report(title, lines) = @reports << [title, Array(lines)]
  def show_sources(sources) = @sources = sources
  def open_project(project) = @projects << project
end

RSpec.describe RbBioLab::Gui::Commands do
  let(:window) { FakeWindow.new }
  let(:commands) do
    RbBioLab::Gui::Ribbon::TABS.flat_map { |tab| tab[:groups] }
                               .flat_map { |group| group[:commands] }
  end

  it "has an answer for every command in the ribbon" do
    undescribed = commands.map { |command| command[:id] }
                          .reject { |id| described_class.described?(id) }
    expect(undescribed).to be_empty
  end

  it "answers every command with something a person can act on" do
    commands.each do |command|
      response = described_class.run(window, command)
      expect(response.text).not_to be_empty, "#{command[:id]} answered nothing"
      expect(response.text).to match(/\w{4}/)
    end
  end

  it "tells a command that cannot run yet what it needs" do
    find_guides = commands.find { |command| command[:id] == :find_guides }
    response = described_class.run(window, find_guides)
    expect(response).not_to be_done
    expect(response.text).to include("needs a target sequence")
    expect(response.text).to include("rbbiolab guides")
  end

  it "names only real command-line commands in that advice" do
    known = RbBioLab::CLI::COMMANDS.map(&:strip).reject(&:empty?)
    described_class::NEEDS.each_value do |(_needs, cli)|
      next unless cli

      expect(known).to include(cli.split[1]), "#{cli} names no command of the CLI"
    end
  end

  it "carries out the commands that need nothing first" do
    expect(described_class.runnable).to include(:cache_status, :biodistribution, :milestones)
    described_class.runnable.each do |id|
      command = commands.find { |entry| entry[:id] == id }
      expect(described_class.run(window, command)).to be_done
    end
  end

  it "lists every reference source with how many are restricted" do
    response = described_class.run(window, { id: :cache_status, label: "Cache" })
    expect(window.sources).to eq(RbBioLab::Data::Source.all)
    expect(response.text).to include("restricted by their terms")
  end

  it "reports only biodistribution that was measured, and never for a person" do
    described_class.run(window, { id: :biodistribution, label: "Biodistribution" })
    title, lines = window.reports.last
    expect(title).to include("what has been measured")
    expect(lines).to all(match(/\(.+\)\z/)) # every line names where the figure came from
    expect(lines.join(" ")).not_to match(/human|patient/i)
  end

  it "keeps the no-human-dose refusal in what the window says" do
    response = described_class.run(window, { id: :milestones, label: "Milestones" })
    expect(response.text).to include("does not calculate a human starting dose")
  end

  it "says the regulatory map is not legal advice" do
    response = described_class.run(window, { id: :regulatory_path, label: "Regulatory path" })
    expect(response.text).to include("not legal advice")
  end
end
