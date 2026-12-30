# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require "rbbiolab/gui/commands"
require "rbbiolab/gui/document"
require "rbbiolab/gui/form"
require "rbbiolab/gui/windows"
require "rbbiolab/gui/system_windows"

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
  attr_reader :reports, :sources, :projects, :document, :forms

  def initialize
    @reports = []
    @sources = []
    @projects = []
    @forms = []
    @document = RbBioLab::Gui::Document.new
  end

  def show_report(title, lines) = @reports << [title, Array(lines)]
  def show_sources(sources) = @sources = sources

  def open_project(project)
    @document.project = project
    @projects << project
  end

  # No chooser without a display, so a file command answers the way it does
  # when the user closes the chooser without choosing.
  def open_file(_kind, id: nil)
    RbBioLab::Gui::Commands::Response.new(id: id, kind: :needs, text: "Opening a file was cancelled.")
  end

  # With no display there is nowhere to save to, so Save answers as it does
  # when the user closes the chooser.
  def save_project_file
    text = if @document.project
             "Saving the project was cancelled."
           else
             "There is no project open to save."
           end
    RbBioLab::Gui::Commands::Response.new(id: :save_project, kind: :needs, text: text)
  end

  # The design windows ask for their parameters the same way; without a display
  # there is no form to fill in, so the stand-in records what was asked for.
  def ask_command(id)
    windows = RbBioLab::Gui::Windows.for(id)
    form = windows.form(id, @document)
    @forms << form
    # A window that asks for nothing answers at once, as it does on screen.
    if form.fields.empty?
      text = begin
        windows.run(id, @document, {}).summary
      rescue RbBioLab::Error => e
        # The window shows the sentence the domain layer wrote, which says
        # what to open next; the stand-in answers the same way.
        e.message
      end
      return RbBioLab::Gui::Commands::Response.new(id: id, kind: :shown, text: text)
    end

    answer(id, "#{id}: #{form.needs || "press Run"}.")
  end

  def ask(command, keys, required: [])
    @forms << RbBioLab::Gui::Form.new(command, keys, required: required)
    flags = keys.map { |key| RbBioLab::Parameters.fetch(key)[:flag] }.join(", ")
    RbBioLab::Gui::Commands::Response.new(id: command, kind: :needs,
                                          text: "#{command}: #{flags} — enter and press Run.")
  end

  def answer(id, text) = RbBioLab::Gui::Commands::Response.new(id: id, kind: :needs, text: text)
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

Then("the ones that cannot run yet say what to do next") do
  waiting = @responses.reject { |_id, response| response.done? }
  expect(waiting).not_to be_empty
  waiting.each_value do |response|
    expect(response.text).to match(/needs|needed|cancelled|press Run|no project open/),
                             "#{response.id} says #{response.text.inspect}"
  end
  # A command either has a window, and then it asks for its fields, or it has
  # none yet, and then it names the command line that does the same work —
  # where there is one. Neither may leave the user with nothing to do next.
  waiting.each do |id, response|
    next unless RbBioLab::Gui::Commands::NEEDS.dig(id, 1)

    expect(response.text).to include("rbbiolab "), "#{id} says #{response.text.inspect}"
  end
end

When("I press the command {string}") do |label|
  @window ||= RecordingWindow.new
  command = RbBioLab::Gui::Ribbon.commands.find { |entry| entry[:label] == label }
  expect(command).not_to be_nil, "the ribbon has no command labelled #{label.inspect}"
  @response = RbBioLab::Gui::Commands.run(@window, command)
end

Then("it lists every reference source with its licence") do
  result = RbBioLab::Gui::SystemWindows.run(:cache_status, @window.document, {})
  expect(result.notes.join(" ")).to include("restricted by their terms")
  listed = result.rows.flatten.map(&:to_s)
  RbBioLab::Data::Source.all.each do |source|
    expect(listed).to include(source.title, source.licence)
  end
end

Then("it asks which serotype, administration route and species, and answers only for an animal") do
  expect(@window.forms.last.fields.map { |field| field[:key] })
    .to include(:serotype, :administration, :species)
  result = RbBioLab::Gui::DeliveryWindows.run(:biodistribution, @window.document,
                                              serotype: "aav9", administration: "intravenous",
                                              species: "mouse")
  rendered = (result.lines + result.notes + Array(result.rows).flatten).join(" ")
  expect(rendered).not_to be_empty
  expect(rendered).not_to match(/human|patient/i)
end

Then("each command of the ribbon is drawn with an icon and its label") do
  RbBioLab::Gui::Ribbon.commands.each do |command|
    drawn = RbBioLab::Gui::Ribbon.button_label(command)
    expect(drawn).to end_with(command[:label])
    expect(drawn).to start_with(RbBioLab::Gui::Ribbon.icon(command[:id]))
  end
end

# An emoji is drawn by a colour font that a desktop may not have, and a
# missing one is a tofu box where the icon should be.
Then("no icon needs a colour emoji font") do
  emoji = RbBioLab::Gui::RibbonIcons::ALL.select { |_, glyph| glyph.codepoints.first >= 0x1F000 }
  expect(emoji.keys).to be_empty
end
