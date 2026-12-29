# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require "spec_helper"
require "rbbiolab/gui/commands"
require "rbbiolab/gui/safety_windows"
require "rbbiolab/gui/system_windows"
require "rbbiolab/gui/document"
require "rbbiolab/gui/form"
require "rbbiolab/gui/windows"
require "rbbiolab/cli"

# The window these run against is a stand-in: the commands are checked here
# without a display, and the visual scenario presses the real buttons in a real
# window. Both are needed — this says what a command answers, that one says the
# button is connected to it at all.
class FakeWindow
  attr_reader :reports, :projects, :sources, :document, :forms

  def initialize
    @reports = []
    @projects = []
    @sources = []
    @forms = []
    @document = RbBioLab::Gui::Document.new
  end

  def show_report(title, lines) = @reports << [title, Array(lines)]
  def show_sources(sources) = @sources = sources

  def open_project(project)
    @document.project = project
    @projects << project
  end

  # There is no chooser without a display, so a file command answers the way
  # it does when the user closes the chooser without choosing one.
  def open_file(_kind, id: nil)
    answer(id, "Opening a file was cancelled.")
  end

  def save_project_file
    answer(:save_project,
           @document.project ? "Saving the project was cancelled." : "There is no project open.")
  end

  def ask(command, keys, required: [])
    @forms << RbBioLab::Gui::Form.new(command, keys, required: required)
    answer(command, "#{command}: #{keys.join(", ")} — enter and press Run.")
  end

  # The design windows ask for their parameters the same way; without a display
  # there is no form to fill in, so the stand-in records what was asked for.
  def ask_command(id)
    form = RbBioLab::Gui::Windows.for(id).form(id, @document)
    @forms << form
    answer(id, "#{id}: #{form.needs || "press Run"}.")
  end

  private

  def answer(id, text) = RbBioLab::Gui::Commands::Response.new(id: id, kind: :needs, text: text)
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

  # Since v2.0.0 every command of the ribbon has a window, so nothing is left
  # in NEEDS. The table and the code that reads it stay: a command added to the
  # ribbon before its window is written belongs there rather than in a button
  # that answers nothing, and this example says what that would have to look
  # like.
  it "has a window for every command of the ribbon" do
    expect(described_class::NEEDS).to be_empty
    expect(described_class.runnable.length).to eq(RbBioLab::Gui::Ribbon.commands.length)
  end

  it "would still say what a command without a window needs" do
    stub_const("RbBioLab::Gui::Commands::NEEDS",
               { invented: ["a window nobody has written", "rbbiolab guides"] })
    response = described_class.run(window, { id: :invented, label: "Invented" })
    expect(response).not_to be_done
    expect(response.text).to include("rbbiolab guides")
  end

  it "opens a form for a command that has a window" do
    find_guides = commands.find { |command| command[:id] == :find_guides }
    response = described_class.run(window, find_guides)
    expect(response.text).to include("press Run")
    expect(window.forms.last.fields.map { |field| field[:key] }).to include(:nuclease)
  end

  it "names only real command-line commands in that advice" do
    known = RbBioLab::CLI::COMMANDS.map(&:strip).reject(&:empty?)
    described_class::NEEDS.each_value do |(_needs, cli)|
      next unless cli

      expect(known).to include(cli.split[1]), "#{cli} names no command of the CLI"
    end
  end

  it "carries out the commands that need nothing first" do
    expect(described_class.immediate).to include(:new_project)
    described_class.immediate.each do |id|
      command = commands.find { |entry| entry[:id] == id }
      expect(described_class.run(window, command)).to be_done
    end
  end

  it "asks the user for the files and the fields the other live commands need" do
    expect(described_class.asks).to include(:open_fasta, :save_project, :choose_nuclease)
    described_class.asks.each do |id|
      command = commands.find { |entry| entry[:id] == id }
      expect(described_class.run(window, command).text).not_to be_empty
    end
  end

  it "lists every reference source with how many are restricted" do
    result = RbBioLab::Gui::SystemWindows.run(:cache_status, RbBioLab::Gui::Document.new, {})
    expect(result.notes.join(" ")).to include("restricted by their terms")
  end

  it "reports only biodistribution that was measured, and never for a person" do
    result = RbBioLab::Gui::DeliveryWindows.run(:biodistribution, RbBioLab::Gui::Document.new,
                                                serotype: "aav9", route: "intravenous",
                                                species: "mouse")
    expect(result.notes.join(" ")).to match(/\(.+\)|reference|Lee|et al|\d{4}/)
    rendered = (result.lines + result.notes + Array(result.rows).flatten).join(" ")
    expect(rendered).not_to match(/human|patient/i)
  end

  it "keeps the no-human-dose refusal in what the window says" do
    result = RbBioLab::Gui::SafetyWindows.run(:milestones, RbBioLab::Gui::Document.new, {})
    expect(result.notes.join(" ")).to include("does not calculate a human starting dose")
  end

  # The regulatory window gained a jurisdiction to pick in v1.5.0, so the
  # disclaimer travels with the answer rather than with the button. It is on
  # every answer, whichever jurisdiction was picked.
  it "says the regulatory map is not legal advice" do
    %w[pl eu].each do |jurisdiction|
      result = RbBioLab::Gui::DeliveryWindows.run(:regulatory_path, RbBioLab::Gui::Document.new,
                                                  jurisdiction: jurisdiction)
      expect(result.notes.join(" ")).to include("not legal advice")
    end
  end

  # A command whose window was written later must not be answered by the
  # hand-written description it had before the window existed: the later
  # definition wins in Ruby, and the window never opens. That is how
  # :biodistribution, :gmo, :consent, :milestones, :programme,
  # :animal_models and :safety_studies were shadowed until v1.9.0.
  it "lets no hand-written handler shadow a command that has a window" do
    source = File.read(File.expand_path("../../lib/rbbiolab/gui/commands.rb", __dir__),
                       encoding: "UTF-8")
    written = source.scan(/^      def do_(\w+)/).flatten.map(&:to_sym)
    expect(written & RbBioLab::Gui::Commands::WINDOWS).to be_empty
  end
end
