# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

When("I compose a CRISPR-Gold particle for muscle") do
  @formulation = RbBioLab::Delivery::Gold.compose(:muscle)
end

When("I compose a CRISPR-Gold particle for the inner ear") do
  @formulation = RbBioLab::Delivery::Gold.compose(:inner_ear)
end

Then("the particle carries the Cas9 protein and the donor on the same core") do
  expect(@formulation.layers.map(&:material)).to include(:protein, :dna)
  expect(@formulation.layers.map(&:name)).to include("donor oligonucleotide")
end

Then("it carries no viral genome and no modified organism") do
  expect(@formulation.viral?).to be(false)
  expect(@formulation.gmo?).to be(false)
end

Then("the formulation says every published result is a local injection") do
  expect(@formulation.warnings.join(" ")).to include("local injection")
end

Then("it says no human study of CRISPR-Gold has been published") do
  expect(@formulation.warnings.join(" ")).to include("no human study")
end

Then("the formulation says the route is plausible and unproven") do
  expect(@formulation.warnings.join(" ")).to include("plausible and unproven")
end

When("I ask for the CRISPR-Gold dose for a {int} g mouse") do |grams|
  @dose = RbBioLab::Delivery::Gold.animal_dose(:mouse, weight_kg: grams / 1000.0)
end

Then("I get the milligrams per kilogram the published study injected") do
  expect(@dose[:cas9_mg_per_kg]).to eq(6.0)
  expect(@dose[:reference]).to include("Lee et al. 2017")
end

When("I ask for the same CRISPR-Gold dose for a person") do
  @refusal = begin
    RbBioLab::Delivery::Gold.animal_dose(:human, weight_kg: 70)
    nil
  rescue RbBioLab::SafetyRefusal => e
    e
  end
end

Then("RbBioLab AI refuses, as it does for every dose") do
  expect(@refusal).to be_a(RbBioLab::SafetyRefusal)
  expect(@refusal.message).to include("does not calculate a dose for a person")
end

When("I ask for the regulatory path in Poland for a somatic muscle design") do
  @path = RbBioLab::Safety::Jurisdiction.path(:pl, design: { gene: "DMD", context: :muscle })
end

Then("the path names the ATMP regulation and the clinical trials regulation") do
  instruments = @path.steps.map(&:instrument).join(" ")
  expect(instruments).to include("1394/2007")
  expect(instruments).to include("536/2014")
end

Then("it names the President of URPL and the Naczelna Komisja Bioetyczna") do
  expect(@path.bodies.join(" ")).to include("URPL")
  expect(@path.bodies.join(" ")).to include("Naczelna Komisja Bioetyczna")
end

Then("it says it is a map of the statutes and not legal advice") do
  expect(@path.notes.join(" ")).to include("not legal advice")
end

When("I ask what a CRISPR-Gold particle changes about the Polish path") do
  @note = RbBioLab::Safety::Jurisdiction.non_viral_note(RbBioLab::Delivery::Gold.compose(:muscle))
end

Then("the answer says the GMO consent does not arise for the product itself") do
  expect(@note).to include("does not arise for the product itself")
end

Then("it says every other step still stands") do
  expect(@note).to include("Every other step stands")
end

When("I ask for the regulatory path in Poland for a germline design") do
  @path = RbBioLab::Safety::Jurisdiction.path(:pl, design: { context: :embryo })
end

Then("no path is laid out") do
  expect(@path.steps).to be_empty
  expect(@path).not_to be_permitted
end

Then("the block names Article {int}\\({int}) of the clinical trials regulation") do |article, para|
  expect(@path.blocks.first[:instrument]).to include("Article #{article}(#{para})")
end
