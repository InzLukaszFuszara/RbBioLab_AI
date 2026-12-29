# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require "spec_helper"
require "rbbiolab/gui/delivery_windows"
require "rbbiolab/gui/document"

# What each window of the Delivery tab asks for, and what it answers.
RSpec.describe RbBioLab::Gui::DeliveryWindows do
  let(:document) { RbBioLab::Gui::Document.new }

  it "asks only for parameters the command line also takes" do
    described_class::ASKS.each do |id, asks|
      asks[:keys].each do |key|
        expect(RbBioLab::Parameters.key?(key)).to be(true), "#{id} asks for #{key}"
      end
      expect(asks[:required] - asks[:keys]).to be_empty
    end
  end

  describe "the payload planner" do
    it "says what the format costs, not only what it is" do
      result = described_class.run(:payload, document, payload: "rnp")
      expect(result.lines.join(" ")).to include("Persistence", "Integration risk")
    end
  end

  describe "AAV capacity" do
    it "says what to do when the cargo does not fit" do
      result = described_class.run(:aav, document, tissue: "liver", cargo: 6_000)
      expect(result.lines.join(" ")).to match(/Strategy: \w+ in \d+ vector/)
      expect(result.notes.join(" ")).not_to be_empty
    end
  end

  describe "the LNP formulation" do
    it "gives the lipids as molar ratios with the N/P the study used" do
      result = described_class.run(:lnp, document, tissue: "liver")
      expect(result.columns).to eq(%w[LIPID MOLAR])
      expect(result.notes.join(" ")).to include("N/P ratio")
    end
  end

  describe "CRISPR-Gold" do
    it "builds the particle layer by layer, with the study behind it" do
      result = described_class.run(:gold, document, tissue: "muscle")
      expect(result.lines.join(" ")).to include("Route:")
      expect(result.lines.join(" ")).to match(/Lee|Nat Biomed Eng|20\d\d/)
    end

    it "gives an animal dose only where an animal was named" do
      result = described_class.run(:gold, document, tissue: "muscle", species: "mouse",
                                                    weight: 0.02)
      expect(result.lines.join(" ")).to include("mg/kg Cas9")
    end
  end

  # RbBioLab AI does not calculate a dose for a person. The refusal is raised
  # in the domain layer, and the window shows it as a refusal in the window
  # itself — not a dialog that can be dismissed, and no field reaches it.
  describe "the no-human-dose refusal" do
    %w[human person patient homo_sapiens].each do |name|
      it "refuses #{name} in the animal dose window" do
        result = described_class.run(:animal_dose, document, species: name)
        expect(result).to be_refusal
        expect(result.lines.join(" ")).to include("does not calculate a dose for a person")
      end
    end

    it "refuses a person in the gold window too" do
      result = described_class.run(:gold, document, tissue: "muscle", species: "human")
      expect(result).to be_refusal
    end
  end

  describe "the animal dose" do
    it "gives the dose a study of that species used, scaled to one animal" do
      result = described_class.run(:animal_dose, document, species: "mouse", weight: 0.02)
      expect(result).not_to be_refusal
      expect(result.lines.join(" ")).to match(/Total: \d/)
    end
  end

  # No quantitative tissue value of ours goes into either answer: the
  # published study's ranking, or the user's own measurements with their
  # denominator.
  describe "biodistribution" do
    it "reports the order a published study found, with its citation" do
      result = described_class.run(:biodistribution, document, serotype: "AAV8",
                                                               species: "mouse")
      expect(result.columns.first).to eq("RANK")
      expect(result.notes.join(" ")).to include("Source:")
    end

    it "hands the user's own measurements back with their denominator" do
      result = described_class.run(:biodistribution, document,
                                   tissues: { "liver" => 100.0, "spleen" => 25.0 })
      expect(result.title).to include("over 2 tissue(s)")
      expect(result.rows.map(&:last)).to include("80.0 %")
    end
  end

  describe "the regulatory path" do
    it "says on every answer that it is a map of the statutes" do
      %w[pl eu].each do |jurisdiction|
        result = described_class.run(:regulatory_path, document, jurisdiction: jurisdiction)
        expect(result.notes.join(" ")).to include("not legal advice")
      end
    end

    it "gives a germline design no path at all" do
      result = described_class.run(:regulatory_path, document, cell_type: "zygote")
      expect(result.refusal? || result.lines.join(" ").match?(/Blocked|germline/)).to be(true)
    end
  end
end
