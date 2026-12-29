# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require "tmpdir"
require "rbbiolab/gui/document"
require "rbbiolab/gui/form"
require "rbbiolab/gui/work"

Given("the window has nothing open") do
  @document = RbBioLab::Gui::Document.new
  expect(@document.summary).to eq("Nothing open.")
end

When("I open the FASTA file {string}") do |path|
  @document ||= RbBioLab::Gui::Document.new
  @document.open(:fasta, path)
end

Then("the window says it holds a {int} bp sequence") do |length|
  expect(@document.summary).to include("#{length} bp")
end

Then("a command asking for a target sequence is given that file by the key the command line uses") do
  expect(@document.options.keys).to eq([:fasta])
  expect(RbBioLab::Parameters.fetch(:fasta)[:flag]).to eq("--fasta")
end

When("I open a FASTA file that is not there") do
  @document ||= RbBioLab::Gui::Document.new
  begin
    @document.open(:fasta, "/nowhere/absent.fa")
  rescue RbBioLab::Error => e
    @refusal = e
  end
end

Then("the window says the file is not there, and nothing is opened") do
  expect(@refusal).to be_a(RbBioLab::FormatError)
  expect(@refusal.message).to include("no such file")
  expect(@document.sequence).to be_nil
end

Given("a project named {string}") do |name|
  @document = RbBioLab::Gui::Document.new
  @document.project = RbBioLab::Project.new(name: name)
end

When("I save it and open it again") do
  path = File.join(Dir.mktmpdir, "project.json")
  @document.save_project(path)
  @reopened = RbBioLab::Gui::Document.new.open(:project, path)
end

Then("the project that comes back is named {string}") do |name|
  expect(@reopened.project.name).to eq(name)
end

When("I save the project") do
  @document.save_project(File.join(Dir.mktmpdir, "project.json"))
rescue RbBioLab::Error => e
  @refusal = e
end

Then("it refuses, because there is no project open") do
  expect(@refusal.message).to include("no project open")
end

Given("the form for {string} asking for a FASTA file, a nuclease and how many to report") do |command|
  @form = RbBioLab::Gui::Form.new(command, %i[fasta nuclease top], required: %i[fasta])
end

Then("its nuclease field offers the nucleases the domain layer knows") do
  expect(@form.choices(:nuclease)).to eq(RbBioLab::Design::Nuclease.names)
end

Then("its nuclease field starts at the default the command line uses") do
  expect(@form.value(:nuclease)).to eq("SpCas9")
end

When("I type {string} into the field for how many to report") do |text|
  @form.set(:top, text)
end

Then("the command would be given the whole number {int}") do |value|
  expect(@form.values[:top]).to eq(value)
end

Then("it says a FASTA file is still needed") do
  expect(@form.needs).to include("--fasta")
end

When("I give it the FASTA file {string}") do |path|
  @form.set(:fasta, path)
end

Then("it is ready to run") do
  expect(@form).to be_complete
end

Given("a command that reads a hundred records and looks at its token") do
  @read = 0
  @work = RbBioLab::Gui::Work.new("Scanning the genome") do |token|
    100.times do
      token.check!
      @read += 1
      sleep 0.002
    end
  end
end

When("I cancel it after the first few") do
  @work.start
  sleep 0.02
  @work.cancel
  @state = @work.wait(5)
end

Then("it stops before the hundredth record") do
  expect(@read).to be < 100
end

Then("the window says it was cancelled") do
  expect(@state).to eq(:cancelled)
end
