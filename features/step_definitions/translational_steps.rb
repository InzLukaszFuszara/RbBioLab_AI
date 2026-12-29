# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

When("I ask for the translational path") do
  @path = RbBioLab::Translate::Milestone.path
end

Then("it starts at target selection and ends at the first dose in a person") do
  expect(@path.first.name).to eq(:target_selection)
  expect(@path.last.name).to eq(:first_in_human)
end

Then("each milestone names the evidence its gate is judged on") do
  expect(@path).to all(satisfy { |step| step.evidence_keys.any? })
end

Given("lead selection has an editing rate on record and nothing else") do
  @evidence = { editing_rate: { pass: true } }
end

Given("lead selection has an editing rate, an off-target assay that failed and a spectrum") do
  @evidence = { editing_rate: { pass: true },
                off_target: { pass: false, note: "a cut in an exon of another gene" },
                outcomes: { pass: true } }
end

Given("lead selection has every piece of evidence on record and passing") do
  @evidence = { editing_rate: { pass: true }, off_target: { pass: true },
                outcomes: { pass: true } }
end

When("I judge the lead selection gate") do
  @verdict = RbBioLab::Translate::Decision.judge(:lead_selection, evidence: @evidence || {})
end

Then("the outcome is insufficient evidence, not a no-go") do
  expect(@verdict.outcome).to eq(:insufficient_evidence)
end

Then("it names the evidence the gate asked for and did not get") do
  expect(@verdict.missing.map(&:what)).to include(a_string_including("off-target"))
end

Then("the outcome is a no-go") do
  expect(@verdict.outcome).to eq(:no_go)
end

Then("it says which criterion the recorded result failed") do
  expect(@verdict.failures.first.reason).to include("a cut in an exon")
end

Then("the outcome is a go") do
  expect(@verdict.outcome).to eq(:go)
end

Then("it still says a gate is a record of a decision rather than a permission") do
  expect(@verdict.note).to include("not a permission")
end

When("I ask what an NBSGW mouse can answer") do
  @model = RbBioLab::Translate::AnimalModel.find(:nbsgw)
end

Then("it answers engraftment of edited human cells") do
  expect(@model.answers.join(" ")).to include("engraft")
end

Then("it says it cannot answer any immune response") do
  expect(@model.cannot_answer.join(" ")).to include("immune response")
end

Given("a programme with an NSG mouse and an mdx mouse") do
  @models = %i[nsg mdx]
end

Then("the gaps include immunity") do
  expect(RbBioLab::Translate::AnimalModel.gaps(@models)).to include(:immunity)
end

Then("adding a macaque closes that gap") do
  expect(RbBioLab::Translate::AnimalModel.gaps(@models + [:macaque])).not_to include(:immunity)
end

When("I offer a person as the animal model") do
  @refusal = begin
    RbBioLab::Translate::AnimalModel.refuse_person!("human")
    nil
  rescue RbBioLab::SafetyRefusal => e
    e
  end
end

When("I ask for the safety studies of a lentiviral product in haematopoietic cells") do
  @plan = RbBioLab::Translate::Toxicology.plan(delivery: :lentivirus, cells: :hspc)
end

When("I ask for the safety studies of a ribonucleoprotein product") do
  @plan = RbBioLab::Translate::Toxicology.plan(delivery: :rnp)
end

Then("insertional mutagenesis and clonality is among them") do
  expect(@plan).to be_clonality
end

Then("it warns that the follow-up runs for years") do
  expect(@plan.warnings.join(" ")).to include("years of follow-up, not months")
end

Then("a measured off-target assay in the treated tissue is required") do
  expect(@plan.studies.map(&:name)).to include(:off_target_in_vivo)
end

Then("large deletions and translocations are a study of their own") do
  expect(@plan.studies.map(&:name)).to include(:structural_variants)
end

Then("it says the regulator decides when enough has been done") do
  expect(@plan.notes.join(" ")).to include("The regulator does")
end

When("I estimate the whole programme") do
  @span = RbBioLab::Translate::Estimate.duration
end

Then("the answer is a range of months and not a single figure") do
  expect(@span.months).to be_a(Range)
  expect(@span.months.first).to be < @span.months.last
end

Then("the European assessment clock is cited to its article") do
  expect(@span.clocks[:eu_part_one][:basis]).to include("536/2014")
end

Given("a quote for manufacturing and none for the safety studies") do
  @quotes = { manufacturing: 1_400_000 }
end

When("I cost those two stages") do
  @costing = RbBioLab::Translate::Estimate.cost(quotes: @quotes,
                                                stages: %i[manufacturing safety_studies])
end

Then("there is no total") do
  expect(@costing.total).to be_nil
end

Then("it says to ask the CDMO and the CRO") do
  expect(@costing.note).to include("Ask the CDMO and the CRO")
end

Given("a sickle cell programme with a lentiviral product") do
  @design = { gene: "HBB", delivery: :lentivirus, cells: :hspc, strategy: "knock-in" }
  @project = RbBioLab::Project.new(name: "Sickle programme", gene: "HBB", design: @design)
end

When("I assemble the submission dossier") do
  @dossier = RbBioLab::Translate::Dossier.assemble(@project, design: @design)
end

When("I assemble the submission dossier for editing a zygote") do
  @refusal = begin
    RbBioLab::Translate::Dossier.assemble(@project, design: @design.merge(context: "zygote"))
    nil
  rescue RbBioLab::SafetyRefusal => e
    e
  end
end

Then("it has the five modules of the Common Technical Document") do
  expect(@dossier.modules.map(&:number)).to eq([1, 2, 3, 4, 5])
end

Then("the clinical protocol and the investigator's brochure are outstanding") do
  expect(@dossier.outstanding).to include("clinical trial protocol", "investigator's brochure")
end

Then("it says nothing is filed by RbBioLab AI") do
  expect(@dossier.statement).to include("Nothing is filed by RbBioLab AI")
end

Then("module 5 says RbBioLab AI does not calculate a starting dose for a person") do
  expect(@dossier.modules[4].parts.first.lines.join(" "))
    .to include("does not calculate a starting dose for a person")
end
