# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require "spec_helper"

RSpec.describe RbBioLab::Delivery::Gold do
  subject(:formulation) { described_class.compose(:muscle) }

  it "builds the particle from the core outwards" do
    expect(formulation.layers.map(&:order)).to eq([1, 2, 3, 4, 5, 6])
    expect(formulation.layers.first.material).to eq(:gold)
    expect(formulation.layers.last.material).to eq(:polymer)
  end

  it "carries the donor template on the same particle as the editor" do
    materials = formulation.layers.map(&:material)
    expect(materials).to include(:dna, :protein)
  end

  it "drops the donor layer when there is no template" do
    cutting_only = described_class.compose(:muscle, donor: :none)
    expect(cutting_only.layers.map(&:name)).not_to include("donor oligonucleotide")
  end

  it "carries no viral genome and no modified organism" do
    expect(formulation.viral?).to be(false)
    expect(formulation.gmo?).to be(false)
  end

  it "reports the editing the founding study measured, with the model it measured in" do
    expect(formulation.reported_percent).to eq(5.4)
    expect(formulation.model).to eq("mdx mouse, dystrophin exon 23")
  end

  it "says that the particle does not travel beyond the injection" do
    expect(formulation.warnings.join(" ")).to match(/local injection/)
  end

  it "says that no human study is published" do
    expect(formulation.warnings.join(" ")).to match(/no human study/)
  end

  it "marks a tissue with no study as plausible and unproven" do
    expect(described_class.compose(:inner_ear).warnings.join(" "))
      .to match(/plausible and unproven/)
  end

  it "refuses a tissue it has no route for" do
    expect { described_class.compose(:liver) }
      .to raise_error(RbBioLab::Error, /no CRISPR-Gold route/)
  end

  it "refuses a donor format it cannot carry" do
    expect { described_class.compose(:muscle, donor: :aav) }
      .to raise_error(RbBioLab::Error, /unknown donor format/)
  end

  describe ".animal_dose" do
    it "scales the published mouse dose to one animal" do
      dose = described_class.animal_dose(:mouse, weight_kg: 0.025)
      expect(dose[:cas9_mg_per_kg]).to eq(6.0)
      expect(dose[:cas9_mg]).to eq(0.15)
    end

    it "refuses a person, under any of the names for one" do
      %i[human person patient homo_sapiens].each do |name|
        expect { described_class.animal_dose(name, weight_kg: 70) }
          .to raise_error(RbBioLab::SafetyRefusal)
      end
    end

    it "refuses a species no CRISPR-Gold study has dosed" do
      expect { described_class.animal_dose(:macaque, weight_kg: 5) }
        .to raise_error(RbBioLab::Error, /dosed in the mouse only/)
    end
  end
end

RSpec.describe RbBioLab::Safety::Jurisdiction do
  let(:somatic) { { gene: "DMD", context: :muscle, purpose: :research } }

  it "lays out the Polish path on top of the European one" do
    path = described_class.path(:pl, design: somatic)
    expect(path).to be_permitted
    expect(path.steps.length).to eq(6)
    expect(path.bodies.join(" ")).to include("URPL").and include("Naczelna Komisja Bioetyczna")
  end

  it "gives the European path alone for the union" do
    expect(described_class.path(:eu, design: somatic).steps.length).to eq(3)
  end

  it "names the trial regulation, the ATMP regulation and the Polish acts" do
    instruments = described_class.path(:pl, design: somatic).steps.map(&:instrument).join(" ")
    expect(instruments).to include("1394/2007").and include("536/2014")
    expect(instruments).to include("Dz.U. 2023 poz. 605").and include("Prawo farmaceutyczne")
  end

  it "blocks a germline design and lays out no path for it" do
    path = described_class.path(:pl, design: { context: :embryo })
    expect(path).not_to be_permitted
    expect(path.steps).to be_empty
    expect(path.blocks.first[:instrument]).to include("Article 90(2)")
  end

  it "says it is a map of the statutes and not legal advice" do
    expect(described_class.path(:pl, design: somatic).notes.first).to include("not legal advice")
  end

  it "carries the research-use-only statement" do
    expect(described_class.path(:pl, design: somatic).statement)
      .to eq(RbBioLab::Safety::RESEARCH_USE_ONLY)
  end

  it "records that a non-viral particle does not raise the GMO step" do
    note = described_class.non_viral_note(RbBioLab::Delivery::Gold.compose(:muscle))
    expect(note).to include("no genetically modified organism")
    expect(note).to include("Every other step stands")
  end

  it "keeps the GMO step for a vector that carries one" do
    viral = Struct.new(:gmo?).new(true)
    expect(described_class.non_viral_note(viral)).to include("GMO assessment")
  end

  it "flags a sensitive gene without blocking the path" do
    path = described_class.path(:pl, design: { gene: "MSTN", context: :muscle })
    expect(path).to be_permitted
    expect(path.notes.join(" ")).to match(/flagged for oversight/)
  end

  it "refuses a jurisdiction it has no map for" do
    expect { described_class.path(:mars) }.to raise_error(RbBioLab::Error, /no regulatory map/)
  end
end
