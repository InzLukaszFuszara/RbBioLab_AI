# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require "spec_helper"
require "rbbiolab"
require "rbbiolab/gui/integration_windows"
require "rbbiolab/gui/document"

# The windows that put the levels side by side. These examples check in the
# window that a gap is shown as a gap, that a disagreement is shown with what it
# points at, that an unphased per-allele reading is refused as a reading, and
# that no threshold is fitted for a person.
RSpec.describe RbBioLab::Gui::IntegrationWindows do
  let(:document) { RbBioLab::Gui::Document.new }

  def run(id, values)
    described_class.run(id, document, values)
  end

  it "runs the five commands of this version and nothing else" do
    expect(described_class::ASKS.keys).to eq(%i[chain disagree allelic verify threshold])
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

  describe "the chain window" do
    it "says in the title how many levels were not measured" do
      result = run(:chain, { measurements: { "protein" => 0.4 }, cell_type: "HEK293" })
      expect(result.title).to include("5 not measured")
    end

    it "shows an unmeasured level as a dash rather than as a number" do
      result = run(:chain, { measurements: { "protein" => 0.4 }, cell_type: "HEK293" })
      expect(result.rows.map { |row| row[1] }).to include("—")
    end

    it "says an arrow is not a mechanism" do
      result = run(:chain, { measurements: { "protein" => 0.4 }, cell_type: "HEK293" })
      expect(result.notes.join(" ")).to include("not a demonstrated mechanism")
    end

    it "refuses a chain with no cell type" do
      expect { run(:chain, { measurements: { "protein" => 0.4 } }) }
        .to raise_error(RbBioLab::ValidationError, /cell type/)
    end
  end

  describe "the disagreement window" do
    it "has a column for what each disagreement points at" do
      result = run(:disagree, { measurements: { "intervention" => 0.8, "protein" => 1.0 },
                                cell_type: "HEK293" })
      expect(result.columns).to include("POINTS_AT", "SETTLED_BY")
    end

    it "counts the disagreements in the title" do
      result = run(:disagree, { measurements: { "transcript" => 0.3, "protein" => 0.95 },
                                cell_type: "HEK293" })
      expect(result.title).to match(/\A\d+ disagreement/)
    end

    it "says agreement is consistent with the chain rather than a demonstration of it" do
      result = run(:disagree, { measurements: { "transcript" => 0.3, "protein" => 0.3 },
                                cell_type: "HEK293" })
      expect(result.title).to include("consistent with the chain rather than a demonstration")
    end

    it "says one measurement is not a chain" do
      result = run(:disagree, { measurements: { "protein" => 0.3 }, cell_type: "HEK293" })
      expect(result.title).to include("not a chain")
    end

    it "never says which measurement is wrong" do
      result = run(:disagree, { measurements: { "transcript" => 0.3, "protein" => 0.95 },
                                cell_type: "HEK293" })
      expect(result.notes.join(" ")).to include("Nothing here decides which measurement")
    end
  end

  describe "the per-allele window" do
    it "leads with the phasing where the reads were not phased" do
      result = run(:allelic, { edited_allele: 1, other_allele: 4 })
      expect(result.title).to include("no allele to attribute this to")
    end

    it "reports the shares once the reads are phased" do
      result = run(:allelic, { edited_allele: 1, other_allele: 4, phased: true })
      expect(result.title).to include("20 %")
    end

    it "warns that mapping bias looks the same" do
      expect(run(:allelic, { edited_allele: 1, other_allele: 4 }).notes.join(" "))
        .to include("result about the aligner")
    end
  end

  describe "the parallel durability window" do
    it "says when a plan is not enough for a durability answer" do
      result = run(:verify, { levels: %w[methylation], time_points: [0] })
      expect(result.title).to include("not enough for a durability answer")
    end

    it "accepts three levels at three time points" do
      result = run(:verify, { levels: %w[methylation transcript protein],
                              time_points: [0, 14, 28] })
      expect(result.title).not_to include("not enough")
    end

    it "says in the title when a finished series diverges" do
      result = run(:verify, { series: { "methylation" => "1.0|1.0|0.95",
                                        "transcript" => "0.2|0.6|1.0" } })
      expect(result.title).to include("The levels diverge")
    end
  end

  describe "the threshold window" do
    let(:response) { { 1.0 => 1.0, 0.6 => 0.9, 0.4 => 0.5, 0.2 => 0.1 } }

    it "shows the refusal in the window when the system is a person" do
      result = run(:threshold, { response: response, model_system: "human" })
      expect(result.title).to include("Refused")
      expect(result).to be_refusal
      expect(result.lines.join(" ")).to include("does not model human patients")
    end

    it "has no field that could turn that refusal off" do
      expect(described_class::ASKS[:threshold][:keys]).to eq(%i[response model_system readout])
    end

    it "names the system in the title, because the threshold belongs to it" do
      result = run(:threshold, { response: response, model_system: "mouse" })
      expect(result.title).to include("In mouse")
      expect(result.title).to include("not in a person")
    end

    it "says plainly where no threshold was found" do
      flat = { 1.0 => 1.0, 0.6 => 1.0, 0.2 => 1.0 }
      expect(run(:threshold, { response: flat, model_system: "mouse" }).title)
        .to include("No threshold found")
    end
  end

  describe "what no window here says" do
    def every_text
      [run(:chain, { measurements: { "protein" => 0.4 }, cell_type: "HEK293" }),
       run(:disagree, { measurements: { "transcript" => 0.3, "protein" => 0.95 },
                        cell_type: "HEK293" }),
       run(:allelic, { edited_allele: 1, other_allele: 4 }),
       run(:verify, { levels: %w[methylation protein], time_points: [0, 28] }),
       run(:threshold, { response: { 1.0 => 1.0, 0.5 => 0.5, 0.1 => 0.1 },
                         model_system: "mouse" })]
        .flat_map { |result| [result.title] + Array(result.notes) }
    end

    it "mentions a human threshold, dose or exposure only to say none is calculated" do
      claiming = every_text.join(" ").split(/(?<=\.)\s+/)
                           .grep(/human (dose|exposure|threshold)/i)
      expect(claiming).to all(match(/no human|not a model of a patient|does not model/i))
    end

    it "never calls anything safe for a patient" do
      expect(every_text.join(" ")).not_to match(/safe for (a|the) patient/)
    end
  end
end
