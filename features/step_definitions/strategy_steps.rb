# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

When("I plan a strategy for {string} with a {string} variant inherited as {string} in {string} cells") \
do |gene, consequence, inheritance, cell_type|
  @plan = RbBioLab.plan_strategy(gene: gene, consequence: consequence, inheritance: inheritance,
                                 zygosity: inheritance == "dominant" ? :heterozygous : :homozygous,
                                 cell_type: cell_type)
rescue RbBioLab::SafetyRefusal => e
  @refusal = e
end

Then("the mechanism is {string}") do |mechanism|
  expect(@plan.mechanism.mechanism.to_s).to eq(mechanism)
end

Then("the recommended strategy is {string}") do |label|
  expect(@plan.recommended.label).to eq(label)
end

Then("the plan says a somatic edit is sufficient") do
  expect(@plan.somatic[:sufficient]).to be(true)
end

Then("the plan leaves somatic sufficiency as an open question") do
  expect(@plan.somatic[:sufficient]).to be(false)
  expect(@plan.somatic[:rationale]).not_to be_empty
end

Then("every strategy names the version that designs it") do
  expect(@plan.strategies).not_to be_empty
  @plan.strategies.each { |candidate| expect(candidate.available).to match(/\Av\d+\.\d+\.\d+\z/) }
end

Then("no strategy offers homology-directed repair") do
  expect(@plan.strategies.flat_map(&:modalities)).not_to include(:hdr)
end

Then("the plan asks for a functional assay before an editing strategy is chosen") do
  expect(@plan.mechanism.next_steps.join(" ")).to include("functional assay")
end

Then("every strategy is marked as one of two incompatible bets") do
  @plan.strategies.each do |candidate|
    expect(candidate.cautions.join(" ")).to include("uncertain")
  end
end

Then("the plan is refused as germline editing") do
  expect(@refusal).to be_a(RbBioLab::SafetyRefusal)
  expect(@refusal.message).to match(/germline/)
end

Then("the wizard's first three steps are {string}") do |labels|
  expect(RbBioLab::Gui::Wizard::STEPS.first(3).map { |step| step[:label] }).to eq(labels.split(", "))
end

Then("the wizard steps of later versions are listed but not available") do
  later = RbBioLab::Gui::Wizard::STEPS.reject { |step| step[:available] }
  expect(later).not_to be_empty
  later.each { |step| expect(step[:prompt]).not_to be_empty }
end

Then("the output names the mechanism, the target cells and the recommended strategy") do
  expect(cli_output).to include("mechanism: loss_of_function")
  expect(cli_output).to include("Haematopoietic stem and progenitor cell")
  expect(cli_output).to include("Point correction")
end
