# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require "rbbiolab"
require "rbbiolab/gui/windows"
require "rbbiolab/gui/form"
require "rbbiolab/gui/document"

# The dropdowns, v3.1.0. Every step reads the window's own form.
def dropdown_form(group, id)
  group.form(id, RbBioLab::Gui::Document.new)
end

def dropdown_choices(key)
  choices = RbBioLab::Parameters.fetch(key)[:choices]
  choices = RbBioLab::Gui::Form::CHOICE_SOURCES.fetch(choices).call if choices.is_a?(Symbol)
  Array(choices).map(&:to_s)
end

When("I open the strategy window without touching the zygosity") do
  @dropdown_form = dropdown_form(RbBioLab::Gui::DesignWindows, :strategy)
end

When("I open the primer window without touching the purpose") do
  @dropdown_form = dropdown_form(RbBioLab::Gui::ConstructWindows, :primers)
end

When("I open the biodistribution window") do
  @dropdown_keys = RbBioLab::Gui::DeliveryWindows::ASKS[:biodistribution][:keys]
end

When("I open the pipeline window") do
  @dropdown_keys = RbBioLab::Gui::NotebookWindows::ASKS[:pipeline][:keys]
end

When("I look at every optional list in every window") do
  @dropdown_fields = RbBioLab::Gui::Windows::GROUPS.flat_map do |group|
    next [] unless group.const_defined?(:ASKS)

    group::ASKS.flat_map do |id, asks|
      (asks[:keys] - Array(asks[:required])).filter_map do |key|
        parameter = RbBioLab::Parameters.fetch(key)
        next unless parameter[:kind] == :choice

        window = group.const_defined?(:DEFAULTS) ? group::DEFAULTS[id] : nil
        standing = (window.is_a?(Hash) ? window[key] : nil) || parameter[:default]
        { key: key, standing: standing&.to_s }
      end
    end
  end
end

Then("the zygosity field says it is not stated") do
  expect(@dropdown_form.value(:zygosity)).to eq(RbBioLab::Parameters::NOT_STATED)
end

Then("the command is given no zygosity at all") do
  expect(RbBioLab::Parameters.convert(:zygosity, @dropdown_form.value(:zygosity))).to be_nil
end

Then("the purpose field holds pcr") do
  expect(@dropdown_form.value(:purpose)).to eq("pcr")
end

Then("the window asks how the vector was given to the animal") do
  expect(@dropdown_keys).to include(:administration)
  expect(dropdown_choices(:administration)).to include("intravenous")
end

Then("it does not offer golden_gate as a way of giving it") do
  expect(dropdown_choices(:administration)).not_to include("golden_gate")
end

Then("the runner field offers nextflow and snakemake") do
  expect(@dropdown_keys).to include(:workflow_engine)
  expect(dropdown_choices(:workflow_engine)).to eq(%w[nextflow snakemake])
end

Then("it does not offer gromacs") do
  expect(dropdown_choices(:workflow_engine)).not_to include("gromacs")
end

Then("each one declares the value it will send") do
  expect(@dropdown_fields.reject { |field| field[:standing] }).to be_empty
end

Then("that value is one of the values it offers") do
  wrong = @dropdown_fields.reject { |field| dropdown_choices(field[:key]).include?(field[:standing]) }
  expect(wrong).to be_empty
end
