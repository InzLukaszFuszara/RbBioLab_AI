# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

RSpec.describe RbBioLab::Delivery::Payload do
  subject(:payload) { described_class }

  it "orders the three formats by how long the editor lasts" do
    lifetimes = %i[rnp mrna plasmid].map { |name| payload.build(name).persistence }
    expect(lifetimes).to eq(%i[hours days weeks])
  end

  it "gives a ribonucleoprotein the default guide chemistry" do
    plan = payload.build(:rnp)
    expect(plan.guide_modifications.map(&:name)).to eq(described_class::DEFAULT_MODIFICATIONS)
    expect(plan.notes.join).to match(/Hendel/)
  end

  it "leaves a plasmid without guide chemistry, because it makes its own guide" do
    expect(payload.build(:plasmid).guide_modifications).to be_empty
  end

  it "warns that a long-lived editor edits more off-target sites" do
    expect(payload.build(:plasmid).warnings.first).to match(/expressed for weeks/)
    expect(payload.build(:rnp).warnings).to be_empty
  end

  it "says which formats cannot integrate" do
    expect(payload.build(:rnp)).to be_integration_free
    expect(payload.build(:plasmid)).not_to be_integration_free
  end

  it "refuses a format and a modification it does not know" do
    expect { payload.build(:peptide) }
      .to raise_error(RbBioLab::UnknownComponentError, /unknown payload format/)
    expect { payload.build(:rnp, modifications: [:locked_nucleic_acid]) }
      .to raise_error(RbBioLab::UnknownComponentError, /unknown guide modification/)
  end
end

RSpec.describe RbBioLab::Delivery::Aav do
  subject(:aav) { described_class }

  it "chooses the serotype with the fewest antibodies against it" do
    plan = aav.plan(3_000, tissue: :liver)
    expect(plan.serotype.tissues).to include(:liver)
    expect(plan.serotype.seroprevalence).to eq(aav.for_tissue(:liver).map(&:seroprevalence).min)
  end

  it "honours a serotype the caller names, and refuses one it does not know" do
    expect(aav.plan(3_000, tissue: :liver, serotype: :AAV8).serotype.name).to eq(:AAV8)
    expect { aav[:AAV42] }.to raise_error(RbBioLab::UnknownComponentError, /unknown AAV serotype/)
  end

  it "fits a small cargo in one capsid" do
    plan = aav.plan(3_000, tissue: :muscle)
    expect(plan).to be_fits
    expect(plan.vector_count).to eq(1)
    expect(plan.overflow).to eq(0)
  end

  it "splits a cargo that is over the packaging limit and says by how much" do
    plan = aav.plan(described_class::CARGO_LIMIT + 500, tissue: :cns)
    expect(plan.strategy).to eq(:split_intein)
    expect(plan.vector_count).to eq(2)
    expect(plan.overflow).to eq(500)
    expect(plan.warnings.first).to match(/over what one capsid packages/)
    expect(plan.notes.join).to match(/split inteins/)
  end

  it "refuses to pretend a huge cargo can be carried" do
    plan = aav.plan(9_000, tissue: :muscle)
    expect(plan.strategy).to eq(:too_large)
    expect(plan.warnings.join).to match(/no strategy here carries 9000 bases/)
  end

  it "warns when most adults carry antibodies to the serotype" do
    plan = aav.plan(2_000, tissue: :retina, serotype: :AAV2)
    expect(plan.warnings.join).to match(/neutralising antibodies/)
  end

  it "says when a serotype is not catalogued for the tissue asked for" do
    plan = aav.plan(2_000, tissue: :retina, serotype: :AAV8)
    expect(plan.warnings.join).to match(/not catalogued as reaching retina/)
  end

  it "has no serotype for a tissue it does not cover" do
    expect { aav.serotype_for(:pancreas) }
      .to raise_error(RbBioLab::UnknownComponentError, /no serotype in the catalogue/)
  end
end

RSpec.describe RbBioLab::Delivery::Lnp do
  subject(:lnp) { described_class }

  it "composes four lipids that add up to a hundred per cent" do
    formulation = lnp.compose(:liver)
    expect(formulation).to be_balanced
    expect(formulation.molar_ratio.keys).to eq(%i[ionisable helper cholesterol peg])
    expect(formulation.molar_ratio[:ionisable]).to eq(50.0)
  end

  it "keeps the total at a hundred when the PEG fraction changes" do
    formulation = lnp.compose(:ex_vivo)
    expect(formulation.molar_ratio[:peg]).to eq(2.5)
    expect(formulation).to be_balanced
  end

  it "refuses a payload a lipid nanoparticle does not carry" do
    expect { lnp.compose(:liver, payload: :rnp) }
      .to raise_error(RbBioLab::UnknownComponentError, /carries mrna/)
  end

  it "refuses a target it has no composition for" do
    expect { lnp.compose(:pancreas) }
      .to raise_error(RbBioLab::UnknownComponentError, /unknown lipid nanoparticle target/)
  end

  it "says that a non-hepatic target needs a fifth lipid" do
    expect(lnp.compose(:lung).warnings.first).to match(/fifth charged lipid/)
    expect(lnp.compose(:liver).warnings.join).not_to match(/fifth charged lipid/)
  end

  it "warns about repeat dosing and about an N/P ratio outside the usual range" do
    expect(lnp.compose(:liver).warnings.join).to match(/anti-PEG antibodies/)
    expect(lnp.compose(:liver, np_ratio: 20).warnings.join).to match(/outside the 3–10/)
  end
end

RSpec.describe RbBioLab::Delivery::Integrating do
  subject(:integrating) { described_class }

  it "raises the risk a step in a cell that renews itself" do
    expect(integrating.assess(:lentivirus, cell_type: :hepatocyte).level).to eq(:moderate)
    expect(integrating.assess(:lentivirus, cell_type: :hspc).level).to eq(:high)
  end

  it "names the clinical history behind each vector" do
    expect(integrating.assess(:gammaretrovirus, cell_type: :hepatocyte).notes.join)
      .to match(/LMO2/)
    expect(integrating.assess(:lentivirus, cell_type: :hepatocyte).notes.join)
      .to match(/No leukaemia/)
  end

  it "asks for the monitoring the history made standard" do
    assessment = integrating.assess(:lentivirus, cell_type: :t_cell)
    expect(assessment.monitoring.join).to match(/vector copy number/)
    expect(assessment.monitoring.join).to match(/insertion-site profile/)
    expect(assessment.monitoring.join).to match(/15 years/)
  end

  it "points at a non-integrating route when the risk is highest" do
    assessment = integrating.assess(:gammaretrovirus, cell_type: :hspc)
    expect(assessment).to be_prefer_alternative
    expect(assessment.warnings.first).to match(/consider an RNP/)
  end

  it "asks for the pseudo-sites of an integrase" do
    expect(integrating.assess(:integrase, cell_type: :hepatocyte).monitoring.join)
      .to match(/pseudo-site occupancy/)
  end

  it "warns about copy number and about a transposase left behind" do
    expect(integrating.assess(:lentivirus, cell_type: :hepatocyte, copy_number: 6).warnings.join)
      .to match(/above the 2–3/)
    expect(integrating.assess(:transposon, cell_type: :hepatocyte).warnings.join)
      .to match(/remobilise the cargo/)
  end

  it "refuses a vector it does not know" do
    expect { integrating.assess(:adenovirus, cell_type: :hepatocyte) }
      .to raise_error(RbBioLab::UnknownComponentError, /unknown integrating vector/)
  end
end

RSpec.describe RbBioLab::Delivery::Dose do
  subject(:dose) { described_class }

  it "scales the protein with the number of cells" do
    one = dose.electroporation(:t_cell, cells: 1_000_000)
    half = dose.electroporation(:t_cell, cells: 500_000)
    expect(half.protein_pmol).to eq(one.protein_pmol / 2)
  end

  it "uses an excess of guide over protein" do
    plan = dose.electroporation(:hspc)
    expect(plan.ratio).to eq(described_class::GUIDE_RATIO)
    expect(plan.guide_pmol).to be > plan.protein_pmol
  end

  it "names the programme and the cuvette the protocol used" do
    expect(dose.electroporation(:hspc).programme).to match(/Lonza/)
    expect(dose.electroporation(:hspc, cells: 100_000).volume_ul).to eq(20)
    expect(dose.electroporation(:hspc).volume_ul).to eq(100)
  end

  it "says every time that the figure is for an experiment, not a person" do
    described_class::PROFILES.each_key do |cell_type|
      expect(dose.electroporation(cell_type).warnings.last).to match(/not a dose for a person/)
    end
  end

  it "refuses to calculate anything for a person" do
    expect { dose.systemic(:liver) }
      .to raise_error(RbBioLab::SafetyRefusal, /does not calculate a dose for a person/)
  end

  it "runs the safety gate before it returns any figure" do
    expect { dose.electroporation(:t_cell, intent: "edit a human embryo germline") }
      .to raise_error(RbBioLab::SafetyRefusal)
  end

  it "refuses a cell type it has no protocol for, naming the ones it has" do
    expect { dose.electroporation(:cardiomyocyte) }
      .to raise_error(RbBioLab::UnknownComponentError, /known cell types: t_cell/)
  end
end

RSpec.describe RbBioLab::Delivery::Animal do
  subject(:animal) { described_class }

  it "scales the published dose per kilogram to one animal" do
    study = animal.vector_dose(:macaque, vector: :AAV8, weight_kg: 4.0)
    expect(study.total_vg).to eq((study.vg_per_kg * 4.0).round)
  end

  it "uses the species' typical weight when none is given" do
    expect(animal.vector_dose(:mouse, vector: :AAV9).weight_kg).to eq(0.025)
  end

  it "picks the low, middle or high end of the published range" do
    low = animal.vector_dose(:macaque, vector: :AAV8, level: :low).vg_per_kg
    high = animal.vector_dose(:macaque, vector: :AAV8, level: :high).vg_per_kg
    mid = animal.vector_dose(:macaque, vector: :AAV8).vg_per_kg
    range = described_class::SPECIES[:macaque].vg_per_kg
    expect([low, mid, high])
      .to eq([range.first, (range.first + range.last) / 2.0, range.last])
  end

  it "refuses a dose level it does not know" do
    expect { animal.vector_dose(:mouse, vector: :AAV8, level: :maximum) }
      .to raise_error(RbBioLab::UnknownComponentError, /unknown dose level/)
  end

  it "names the study behind every figure" do
    expect(animal.vector_dose(:macaque, vector: :AAV8).notes.join).to match(/Hinderer/)
    expect(animal.vector_dose(:pig, vector: :AAV9).notes.join).to match(/Wang/)
  end

  it "says every time that the dose belongs to that species alone" do
    described_class::SPECIES.each_key do |species|
      expect(animal.vector_dose(species, vector: :AAV8).warnings.first)
        .to match(/not a dose derived for another species or for a person/)
    end
  end

  it "warns at the top of the primate range, where toxicity has been reported" do
    expect(animal.vector_dose(:macaque, vector: :AAV8, level: :high).warnings.join)
      .to match(/liver injury, thrombocytopenia and complement/)
    expect(animal.vector_dose(:macaque, vector: :AAV8, level: :low).warnings.join)
      .not_to match(/thrombocytopenia/)
  end

  it "says the protocol and its ethics approval decide the dose" do
    expect(animal.vector_dose(:mouse, vector: :AAV8).warnings.last)
      .to match(/ethics approval/)
  end

  it "refuses a person, by any of the names a person goes by" do
    %i[human person patient homo_sapiens].each do |species|
      expect { animal.vector_dose(species, vector: :AAV8, weight_kg: 70) }
        .to raise_error(RbBioLab::SafetyRefusal, /does not calculate a dose for a person/)
    end
  end

  it "refuses a species it has no published study for" do
    expect { animal.vector_dose(:ferret, vector: :AAV8) }
      .to raise_error(RbBioLab::UnknownComponentError, /known species: mouse/)
  end

  it "runs the safety gate before any figure" do
    expect { animal.vector_dose(:macaque, vector: :AAV8, intent: "edit a human embryo germline") }
      .to raise_error(RbBioLab::SafetyRefusal)
  end
end
