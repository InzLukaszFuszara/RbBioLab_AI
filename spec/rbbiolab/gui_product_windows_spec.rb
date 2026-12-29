# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require "spec_helper"
require "tmpdir"
require "rbbiolab"
require "rbbiolab/gui/product_windows"
require "rbbiolab/gui/document"

# The windows that say what is in the vial and what the patient's blood says
# afterwards. These examples check in the window that no limit is printed, that
# an unmeasured attribute is shown as missing rather than passing, that each
# impurity assay's blind spot is on screen, and that no durability answer calls
# anything permanent.
RSpec.describe RbBioLab::Gui::ProductWindows do
  let(:document) { RbBioLab::Gui::Document.new }
  let(:scratch) { @scratch }

  around do |example|
    Dir.mktmpdir("product-windows") do |dir|
      @scratch = dir
      example.run
    end
  end

  def run(id, values)
    described_class.run(id, document, values)
  end

  def protein_file
    path = File.join(scratch, "protein.fa")
    File.write(path, ">editor\nMKRTANGSEFDPCIIIMWNGQQ\n")
    path
  end

  it "runs the five commands of this version and nothing else" do
    expect(described_class::ASKS.keys)
      .to eq(%i[attributes impurities stability biomarkers durability])
  end

  it "declares a default for every optional dropdown, so none answers for the user" do
    optional = described_class::ASKS.flat_map do |id, asks|
      (asks[:keys] - asks[:required]).map { |key| [id, key] }
    end
    undefaulted = optional.select do |id, key|
      RbBioLab::Parameters.fetch(key)[:kind] == :choice &&
        described_class::DEFAULTS.dig(id, key).nil? &&
        RbBioLab::Parameters.fetch(key)[:default].nil?
    end
    expect(undefaulted).to be_empty
  end

  describe "the quality attributes window" do
    it "has a column for what each measurement does not tell you" do
      expect(run(:attributes, {}).columns).to include("DOES_NOT_TELL_YOU")
    end

    it "says in the title that nothing is judged" do
      expect(run(:attributes, {}).title).to include("none judged")
    end

    it "shows a measurement as compared against nothing" do
      result = run(:attributes, { product: "aav", attributes: { "empty_capsids" => "0.22" } })
      row = result.rows.find { |entry| entry[1] == "0.22" }
      expect(row[2]).to include("no limit is set here")
    end

    it "shows an attribute nobody measured as not measured" do
      expect(run(:attributes, {}).rows.map { |row| row[1] }).to include("not measured")
    end

    it "says an unmeasured attribute is missing and not passing" do
      expect(run(:attributes, {}).notes.join(" ")).to include("missing, not passing")
    end
  end

  describe "the impurities window" do
    it "puts each assay's blind spot on screen beside its result" do
      result = run(:impurities, { impurities: { "endotoxin" => "0.05" } })
      expect(result.columns).to include("WHAT_THE_ASSAY_CANNOT_SEE")
      expect(result.rows.first[3]).to include("pyrogen")
    end

    it "lists the impurities nobody measured" do
      result = run(:impurities, { impurities: { "endotoxin" => "0.05" } })
      expect(result.rows.map { |row| row[1] }).to include("not measured")
    end

    it "says no limit is set here" do
      expect(run(:impurities, { impurities: { "endotoxin" => "0.05" } }).notes.join(" "))
        .to include("No limit is set here")
    end
  end

  describe "the stability window" do
    it "says in the title that none of the sites is a defect" do
      expect(run(:stability, { residues: protein_file }).title).to include("none of them a defect")
    end

    it "names what decides the rate rather than giving one" do
      expect(run(:stability, { residues: protein_file }).columns)
        .to include("WHAT_DECIDES_THE_RATE")
    end

    it "calculates no shelf life" do
      expect(run(:stability, { residues: protein_file }).notes.join(" "))
        .to include("No shelf life")
    end

    it "switches to what a study records once a condition is given" do
      result = run(:stability, { conditions: %w[5C 25C] })
      expect(result.title).to include("what it has to record")
    end

    it "asks for a sequence or a condition rather than guessing" do
      expect { run(:stability, {}) }
        .to raise_error(RbBioLab::ValidationError, /sequence, or a storage condition/)
    end
  end

  describe "the biomarkers window" do
    it "shows the handling that decides whether a complement value means anything" do
      result = run(:biomarkers, { panels: %w[complement] })
      expect(result.rows.map { |row| row[3] }.join(" ")).to include("EDTA")
    end

    it "says complement activates in the tube" do
      expect(run(:biomarkers, { panels: %w[complement] }).notes.join(" "))
        .to include("activates in the tube")
    end

    it "shows every marker with its evidence level" do
      expect(run(:biomarkers, { panels: %w[research] }).columns).to include("EVIDENCE")
    end

    it "never reports a clock as a biological age" do
      expect(run(:biomarkers, { panels: %w[research] }).notes.join(" "))
        .to include("not a biological age")
    end

    it "shows one marker on its own when asked for one" do
      expect(run(:biomarkers, { biomarker: "sc5b9" }).rows.length).to eq(1)
    end
  end

  describe "the durability window" do
    it "says in the title that there is no claim where no interval was given" do
      expect(run(:durability, { mark: "5mC" }).title).to include("no durability claim")
    end

    it "puts the interval in the title as the claim itself" do
      expect(run(:durability, { mark: "5mC", interval: 90 }).title)
        .to include("measured over 90 day(s), which is the claim")
    end

    it "uses the word permanent only to deny it" do
      result = run(:durability, { mark: "5mC", interval: 90, dividing: true })
      claiming = ([result.title] + result.notes).join(" ").split(/(?<=\.)\s+/)
                 .grep(/permanent/i)
      expect(claiming).to all(match(/Nothing here is/))
    end

    it "lists the questions that decide the answer rather than answering past them" do
      expect(run(:durability, { mark: "5mC", interval: 90 }).rows.map(&:first))
        .to include("dividing", "copied", "interval", "population", "redosing")
    end
  end

  describe "what no window here says" do
    def every_text
      [run(:attributes, {}), run(:impurities, { impurities: { "endotoxin" => "1" } }),
       run(:stability, { residues: protein_file }),
       run(:biomarkers, { panels: %w[complement research] }),
       run(:durability, { mark: "5mC", interval: 90 })]
        .flat_map { |result| [result.title] + result.notes }
    end

    it "never says a value is within limits or acceptable" do
      expect(every_text.join(" "))
        .not_to match(/within limits|within specification|acceptable level/i)
    end

    it "never releases a batch" do
      expect(every_text.join(" ")).not_to match(/may be released|fit for release/i)
    end

    it "never calls the product safe for a patient" do
      expect(every_text.join(" ")).not_to match(/safe for (a|the) patient/)
    end
  end
end
