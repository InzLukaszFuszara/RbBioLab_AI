# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require "spec_helper"
require "rbbiolab"
require "rbbiolab/gui/windows"
require "rbbiolab/gui/document"
require "rbbiolab/gui/form"

# A dropdown always shows something, so an optional one with no declared
# default answers for the user: the first entry of the list is selected and
# sent as though it had been chosen. These examples hold the rule the whole
# application was brought to in v3.1.0 — every optional choice field declares
# what it will send, that value is one of the values it offers, and where no
# value is a safe answer the field offers "not stated" and sends nothing.
RSpec.describe "the optional dropdowns" do
  # Every optional choice field of every window, as [group, window, key].
  def self.optional_choices
    RbBioLab::Gui::Windows::GROUPS.flat_map do |group|
      next [] unless group.const_defined?(:ASKS)

      group::ASKS.flat_map do |id, asks|
        (asks[:keys] - Array(asks[:required])).filter_map do |key|
          parameter = RbBioLab::Parameters.fetch(key)
          [group, id, key, parameter] if parameter[:kind] == :choice
        end
      end
    end
  end

  # The values a field offers, with a list the form fills in at run time
  # resolved the way the window resolves it.
  def self.offered(parameter)
    choices = parameter[:choices]
    choices = RbBioLab::Gui::Form::CHOICE_SOURCES.fetch(choices).call if choices.is_a?(Symbol)
    Array(choices).map(&:to_s)
  end

  # What the window will send for a field the user never touches.
  def self.standing_value(group, id, key, parameter)
    declared = group.const_defined?(:DEFAULTS) ? group::DEFAULTS[id] : nil
    window = declared.is_a?(Hash) ? declared[key] : nil
    (window || parameter[:default])&.to_s
  end

  optional_choices.each do |group, id, key, parameter|
    name = "#{group.name.split("::").last}##{id} #{key}"
    standing = standing_value(group, id, key, parameter)
    choices = offered(parameter)

    it "#{name} says what it will send when nobody touches it" do
      expect(standing).not_to be_nil
    end

    it "#{name} sends a value it actually offers" do
      expect(choices).to include(standing)
    end
  end

  it "turns the not-stated entry back into nothing, so the command sees no answer" do
    expect(RbBioLab::Parameters.convert(:zygosity, RbBioLab::Parameters::NOT_STATED)).to be_nil
    expect(RbBioLab::Parameters.convert(:zygosity, "homozygous")).to eq("homozygous")
  end

  it "offers the not-stated entry only where a command can do without the answer" do
    without = RbBioLab::Parameters.all.select do |parameter|
      Array(parameter[:choices]).include?(RbBioLab::Parameters::NOT_STATED)
    end
    expect(without.map { |parameter| parameter[:key] }).to match_array(%i[zygosity donor study])
  end

  describe "the fields that were sending the wrong list" do
    let(:document) { RbBioLab::Gui::Document.new }

    it "asks a biodistribution window how the vector was given, not how it was assembled" do
      field = RbBioLab::Gui::DeliveryWindows::ASKS[:biodistribution][:keys]
      expect(field).to include(:administration)
      expect(field).not_to include(:route)
      expect(RbBioLab::Parameters.fetch(:administration)[:choices]).to include("intravenous")
    end

    it "asks a pipeline window for a workflow runner, not a dynamics engine" do
      field = RbBioLab::Gui::NotebookWindows::ASKS[:pipeline][:keys]
      expect(field).to include(:workflow_engine)
      expect(RbBioLab::Parameters.fetch(:workflow_engine)[:choices]).to eq(%w[nextflow snakemake])
    end

    it "asks an LNP window what the particle carries, in the words the formulation takes" do
      field = RbBioLab::Gui::DeliveryWindows::ASKS[:lnp][:keys]
      expect(field).to include(:lnp_payload)
      expect(RbBioLab::Parameters.fetch(:lnp_payload)[:choices])
        .to eq(%w[mrna_sgrna mrna sgrna])
    end

    it "draws the biodistribution a left-alone window asks for" do
      result = RbBioLab::Gui::DeliveryWindows.run(:biodistribution, document, {})
      expect(result.title).to include("intravenous")
    end

    it "builds the particle a left-alone LNP window asks for" do
      result = RbBioLab::Gui::DeliveryWindows.run(:lnp, document, { tissue: "liver" })
      expect(result).not_to be_nil
    end
  end

  describe "a window left alone" do
    let(:document) { RbBioLab::Gui::Document.new }

    it "sends the gold window the donor the published study used" do
      form = RbBioLab::Gui::DeliveryWindows.form(:gold, document)
      expect(form.value(:donor)).to eq("ssodn")
    end

    it "sends the programme window the EU instruments the Polish ones implement" do
      form = RbBioLab::Gui::SafetyWindows.form(:programme, document)
      expect(form.value(:jurisdiction)).to eq("eu")
    end

    it "sends the packet window the Polish route, as its own code reads it" do
      form = RbBioLab::Gui::SafetyWindows.form(:packet, document)
      expect(form.value(:jurisdiction)).to eq("pl")
    end

    it "sends no zygosity at all until the user picks one" do
      form = RbBioLab::Gui::DesignWindows.form(:strategy, document)
      expect(form.value(:zygosity)).to eq(RbBioLab::Parameters::NOT_STATED)
      expect(RbBioLab::Parameters.convert(:zygosity, form.value(:zygosity))).to be_nil
    end
  end
end
