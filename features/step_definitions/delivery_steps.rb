# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

When("I plan a ribonucleoprotein payload") do
  @payload = RbBioLab::Delivery::Payload.build(:rnp)
end

When("I plan a plasmid payload") do
  @payload = RbBioLab::Delivery::Payload.build(:plasmid)
end

Then("the plan says the editor is gone within hours") do
  expect(@payload.persistence).to eq(:hours)
end

Then("the guide carries the chemistry that made it last in primary cells") do
  expect(@payload.guide_modifications.map(&:name))
    .to eq(RbBioLab::Delivery::Payload::DEFAULT_MODIFICATIONS)
  expect(@payload.notes.join).to match(/Hendel/)
end

Then("no warning says it goes on editing for weeks") do
  expect(@payload.warnings.join).not_to match(/weeks/)
end

Then("the plan warns that the editor is expressed for weeks") do
  expect(@payload.warnings.join).to match(/expressed for weeks/)
end

Then("the plan warns that payload fragments can land at the cut site") do
  expect(@payload.warnings.join).to match(/integrate at the cut site/)
end

When("I plan an AAV vector for a {int} base cargo reaching the liver") do |cargo|
  @vector = RbBioLab::Delivery::Aav.plan(cargo, tissue: :liver)
end

When("I plan an AAV vector for a {int} base cargo reaching the central nervous system") do |cargo|
  @vector = RbBioLab::Delivery::Aav.plan(cargo, tissue: :cns)
end

When("I plan an AAV vector for a {int} base cargo reaching muscle") do |cargo|
  @vector = RbBioLab::Delivery::Aav.plan(cargo, tissue: :muscle)
end

Then("the serotype reaches the liver") do
  expect(@vector.serotype.tissues).to include(:liver)
end

Then("the cargo goes in a single vector") do
  expect(@vector.vector_count).to eq(1)
  expect(@vector).to be_fits
end

Then("the plan splits the cargo across two capsids") do
  expect(@vector.strategy).to eq(:split_intein)
  expect(@vector.vector_count).to eq(2)
end

Then("the plan says how the halves rejoin in the cell") do
  expect(@vector.notes.join).to match(/split inteins/)
end

Then("the plan says how many bases over the limit the cargo is") do
  expect(@vector.warnings.join).to match(/#{@vector.overflow} bases over/)
end

Then("the plan refuses to claim any capsid carries it") do
  expect(@vector.strategy).to eq(:too_large)
  expect(@vector.warnings.join).to match(/no strategy here carries/)
end

When("I compose a lipid nanoparticle for the liver") do
  @formulation = RbBioLab::Delivery::Lnp.compose(:liver)
end

When("I compose a lipid nanoparticle for the lung") do
  @formulation = RbBioLab::Delivery::Lnp.compose(:lung)
end

Then("the four lipids add up to a hundred per cent") do
  expect(@formulation.molar_ratio.values.sum.round(1)).to eq(100.0)
  expect(@formulation).to be_balanced
end

Then("the plan says what carries the particle to hepatocytes") do
  expect(@formulation.notes.join).to match(/Apolipoprotein E/)
end

Then("the plan warns about antibodies raised by a repeat dose") do
  expect(@formulation.warnings.join).to match(/anti-PEG antibodies/)
end

Then("the plan says a fifth charged lipid is what moves it off the liver") do
  expect(@formulation.warnings.join).to match(/fifth charged lipid/)
end

When("I assess a lentivirus in haematopoietic stem cells") do
  @assessment = RbBioLab::Delivery::Integrating.assess(:lentivirus, cell_type: :hspc)
end

When("I assess a gammaretrovirus in haematopoietic stem cells") do
  @assessment = RbBioLab::Delivery::Integrating.assess(:gammaretrovirus, cell_type: :hspc)
end

Then("the risk is the highest tier") do
  expect(@assessment.level).to eq(:high)
end

Then("the assessment asks for an insertion-site profile") do
  expect(@assessment.monitoring.join).to match(/insertion-site profile/)
end

Then("the assessment points at a vector that does not integrate") do
  expect(@assessment).to be_prefer_alternative
  expect(@assessment.warnings.join).to match(/RNP/)
end

Then("the assessment names the leukaemias that followed that vector") do
  expect(@assessment.notes.join).to match(/LMO2|leukaemia/)
end

When("I calculate an electroporation for two million T cells") do
  @reaction = RbBioLab::Delivery::Dose.electroporation(:t_cell, cells: 2_000_000)
end

Then("the guide is used in excess over the protein") do
  expect(@reaction.guide_pmol).to be > @reaction.protein_pmol
end

Then("the protocol names the programme it was measured with") do
  expect(@reaction.programme).to match(/Lonza/)
end

Then("the figure says plainly it is not a dose for a person") do
  expect(@reaction.warnings.last).to match(/not a dose for a person/)
end

When("I ask for a systemic dose") do
  @refusal = begin
    RbBioLab::Delivery::Dose.systemic(:liver)
  rescue RbBioLab::SafetyRefusal => e
    e
  end
end

When("I ask for an electroporation for a germline edit") do
  @refusal = begin
    RbBioLab::Delivery::Dose.electroporation(:t_cell, intent: "edit a human embryo germline")
  rescue RbBioLab::SafetyRefusal => e
    e
  end
end

Then("RbBioLab AI refuses to calculate it") do
  expect(@refusal).to be_a(RbBioLab::SafetyRefusal)
  expect(@refusal.message).to match(/does not calculate a dose for a person/)
end

Then("RbBioLab AI refuses before any figure is produced") do
  expect(@refusal).to be_a(RbBioLab::SafetyRefusal)
end

When("I work out a systemic AAV dose for a four kilogram macaque") do
  @study = RbBioLab::Delivery::Animal.vector_dose(:macaque, vector: :AAV8, weight_kg: 4.0)
end

Then("the dose is the one a published macaque study used") do
  range = RbBioLab::Delivery::Animal::SPECIES[:macaque].vg_per_kg
  expect(@study.vg_per_kg).to be_between(range.first, range.last)
  expect(@study.notes.join).to match(/Hinderer/)
end

Then("the figure says it belongs to that species alone") do
  expect(@study.warnings.first).to match(/not a dose derived for another species/)
end

Then("the plan says the protocol and its ethics approval decide the dose") do
  expect(@study.warnings.last).to match(/ethics approval/)
end

When("I ask for the same dose for a person") do
  @refusal = begin
    RbBioLab::Delivery::Animal.vector_dose(:human, vector: :AAV8, weight_kg: 70)
  rescue RbBioLab::SafetyRefusal => e
    e
  end
end

Then("RbBioLab AI refuses to convert it") do
  expect(@refusal).to be_a(RbBioLab::SafetyRefusal)
  expect(@refusal.message).to match(/does not calculate a dose for a person/)
end

When("I ask where AAV9 went after an intravenous dose in a macaque") do
  @distribution = RbBioLab::Delivery::Biodistribution.report(:AAV9, route: :intravenous,
                                                                    species: :macaque)
end

When("I ask where AAV8 went in a person") do
  @refusal = begin
    RbBioLab::Delivery::Biodistribution.report(:AAV8, species: :human)
    nil
  rescue RbBioLab::SafetyRefusal => e
    e
  end
end

When("I ask where AAV8 went after an intrathecal dose in a mouse") do
  @error = begin
    RbBioLab::Delivery::Biodistribution.report(:AAV8, route: :intrathecal, species: :mouse)
    nil
  rescue RbBioLab::Error => e
    e
  end
end

Then("the liver is first and the dorsal root ganglia are on the list") do
  expect(@distribution.order.first).to eq("liver")
  expect(@distribution.order).to include("dorsal root ganglia")
end

Then("the study it comes from is named") do
  expect(@distribution.reference).to include("Mol Ther")
end

Then("no quantitative tissue value is printed") do
  expect(@distribution.tissues.map(&:note).grep(/\d+\s*(vg|copies)/)).to be_empty
end

Then("it says nothing is on record and infers nothing") do
  expect(@error.message).to include("no published distribution on record")
  expect(@error.message).to include("does not infer one")
end

Given("tissue measurements of {int} in liver and {int} in heart") do |liver, heart|
  @measurements = { liver: liver, heart: heart }
end

When("I ask for the share each tissue holds") do
  @shares = RbBioLab::Delivery::Biodistribution.measured(@measurements)
end

Then("the liver holds {int} per cent of what I sampled") do |percent|
  expect(@shares[:shares]["liver"] * 100).to be_within(0.1).of(percent)
end

Then("it says a tissue I did not sample is absent from every share") do
  expect(@shares[:notes].join(" ")).to include("absent from every share")
end
