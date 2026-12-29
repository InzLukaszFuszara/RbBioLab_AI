# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require "spec_helper"

RSpec.describe RbBioLab::Delivery::Biodistribution do
  it "reports the pattern a study found, strongest tissue first" do
    report = described_class.report(:AAV8, route: :intravenous, species: :mouse)
    expect(report.order.first).to eq("liver")
    expect(report.reference).to include("Zincarelli")
    expect(report.tissues.first.rank).to eq(:first)
  end

  it "keeps each species' pattern to that species" do
    mouse = described_class.report(:AAV9, species: :mouse)
    macaque = described_class.report(:AAV9, species: :macaque)
    expect(mouse.order).to include("brain")
    expect(macaque.order).to include("dorsal root ganglia")
    expect(mouse.order).not_to eq(macaque.order)
  end

  it "prints no quantitative tissue value of its own" do
    report = described_class.report(:AAV8, species: :mouse)
    numbers = report.tissues.map(&:note).grep(/\d+(\.\d+)?\s*(vg|copies|%)/)
    expect(numbers).to be_empty
    expect(report.notes.join(" ")).to include("No quantitative value is printed here")
  end

  it "refuses a person, by any of the names" do
    %w[human person patient homo_sapiens].each do |name|
      expect { described_class.report(:AAV8, species: name) }
        .to raise_error(RbBioLab::SafetyRefusal)
    end
  end

  it "refuses a person for a measurement table too" do
    expect { described_class.measured({ liver: 10 }, species: :human) }
      .to raise_error(RbBioLab::SafetyRefusal)
  end

  it "invents no pattern for a combination nothing was published for" do
    expect { described_class.report(:AAV8, route: :intrathecal, species: :mouse) }
      .to raise_error(RbBioLab::Error, /does not infer one/)
  end

  it "reports your own measurements with their denominator and nothing added" do
    result = described_class.measured({ liver: 1200, heart: 300, "spleen" => 100 })
    expect(result[:shares]["liver"]).to eq(0.75)
    expect(result[:total]).to eq(1600.0)
    expect(result[:notes].join(" ")).to include("not of the animal")
  end

  it "says a tissue nobody sampled is missing from every share" do
    result = described_class.measured({ liver: 1 })
    expect(result[:notes].join(" ")).to include("A tissue you did not sample is absent")
  end

  it "refuses an empty or zero measurement table" do
    expect { described_class.measured({}) }.to raise_error(RbBioLab::Error, /at least one/)
    expect { described_class.measured({ liver: 0 }) }.to raise_error(RbBioLab::Error, /zero/)
  end

  it "says the gold particle acts where it is injected and travels nowhere" do
    report = described_class.report(:gold, route: :intramuscular, species: :mouse)
    expect(report.order).to eq(["injected muscle"])
    expect(report.tissues.first.note).to include("does not travel")
  end

  it "carries the caveats that have misled programmes" do
    expect(described_class::CAVEATS.join(" "))
      .to include("not a tissue the vector did not reach")
    expect(described_class::CAVEATS.join(" ")).to include("does not scale a distribution")
  end

  it "lists what it has a study for" do
    expect(described_class.studied).to include(a_hash_including(vector: :AAV8, species: :mouse))
  end
end
