# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require "date"

When("I classify work delivered by lentivirus") do
  @obligation = RbBioLab::Safety::Gmo.classify(delivery: :lentivirus)
end

When("I classify work delivered by a ribonucleoprotein") do
  @obligation = RbBioLab::Safety::Gmo.classify(delivery: :rnp)
end

When("I classify work delivered by lentivirus in human primary cells") do
  @obligation = RbBioLab::Safety::Gmo.classify(delivery: :lentivirus, host: "human primary cells")
end

Then("it is contained use, notified before the work starts") do
  expect(@obligation.regime).to eq(:contained_use)
  expect(@obligation.steps.join(" ")).to include("before the work starts")
end

Then("the Polish authority and the register are named") do
  expect(@obligation.authority).to include("Minister Klimatu i Środowiska")
  expect(@obligation.authority).to include("rejestry")
end

Then("no GMO notification arises for the formulation") do
  expect(@obligation.regime).to eq(:none)
  expect(@obligation).not_to be_notifiable
end

Then("it still says the clinical-trial regime applies in full") do
  expect(@obligation.notes.join(" ")).to include("clinical-trial regime still applies in full")
end

Then("the classification says the edited subject is governed by medicinal-product law") do
  expect(@obligation.notes.join(" ")).to include("medicinal-product and clinical-trial law")
end

Given("a complete consent record for HBB correction") do
  @consent = { purpose: "HBB correction", withdrawal: true, findings: :actionable,
               secondary_use: :none, retention_years: 20, signed_on: Date.today.to_s }
end

Given("a consent record with no answer about incidental findings") do
  step("a complete consent record for HBB correction")
  @consent = @consent.except(:findings)
end

Then("the review names the missing element and says what it is for") do
  review = RbBioLab::Safety::Consent.review(@consent)
  expect(review.missing.map { |item| item[:element] }).to eq([:findings])
  expect(review.missing.first[:why]).to include("incidental finding")
end

When("the sample is about to be used for a muscular dystrophy study") do
  @review = RbBioLab::Safety::Consent.review(@consent, protocol: "muscular dystrophy")
end

Then("the review says the consented purpose does not cover it") do
  expect(@review.warnings.join(" ")).to include("does not cover")
end

Given("a project with a patient variant file attached") do
  @project = RbBioLab::Project.new(name: "HBB correction", gene: "HBB",
                                   design: { target: :somatic, cells: :hspc, purpose: :research })
  construct = @project.add_construct(name: "pX458-HBB-g3", kind: :plasmid)
  experiment = @project.add_experiment(construct_id: construct[:id], title: "editing rate")
  @project.attach_data(experiment_id: experiment[:id], path: "patient_HBB.vcf", kind: :vcf)
end

Then("the check says the data is special category under the GDPR") do
  expect(RbBioLab::Safety::DataProtection.check(@project)).to be_special_category
end

Then("it lists the data protection impact assessment among the obligations") do
  expect(RbBioLab::Safety::DataProtection.check(@project).obligations.join(" "))
    .to include("Article 35")
end

Then("it says the file stays on this machine") do
  expect(RbBioLab::Safety::DataProtection.check(@project).notes.join(" "))
    .to include("stay on this machine")
end

Then("the lawful ground falls back to Article {int}\\({int})\\({word})") do |article, para, point|
  check = RbBioLab::Safety::DataProtection.check(@project)
  expect(check.ground).to include("Article #{article}(#{para})(#{point})")
end

Then("the missing consent record is reported as a finding") do
  expect(RbBioLab::Safety::DataProtection.check(@project).findings.join(" "))
    .to include("no consent record is attached")
end

When("I prepare a submission for a clinical trial") do
  @submission = RbBioLab::Safety::Ethics.review(:clinical_trial)
end

Then("it goes to the Naczelna Komisja Bioetyczna") do
  expect(@submission.committee).to eq("Naczelna Komisja Bioetyczna")
end

Then("the submission says that no answer is not an approval") do
  expect(@submission.notes.join(" ")).to include("No answer is not an approval")
end

When("I ask what a programme has to produce in the United States") do
  @plan = RbBioLab::Safety::Programme.plan(:us)
end

Then("it enters through an IND and names the RMAT designation") do
  expect(@plan.entry).to include("21 CFR Part 312")
  expect(@plan.expedited.join(" ")).to include("RMAT")
end

Then("the toxicology is under GLP and the manufacturing under GMP") do
  expect(@plan.stage(:non_clinical).standard).to include("Good Laboratory Practice")
  expect(@plan.stage(:manufacturing).standard).to include("GMP")
end

Then("the potency assay has to measure editing, not only protein") do
  expect(@plan.stage(:cmc).outputs.join(" ")).to include("measures editing, not only protein")
end

When("I assemble the submission packet") do
  @packet = RbBioLab::Safety::Packet.assemble(
    @project, design: { gene: "HBB", context: :hspc, delivery: "lentivirus",
                        patient_variants: true, host: "human primary cells" },
              consent: @consent, provided: %w[protocol consent_form]
  )
end

Then("RbBioLab AI fills in the gate, the GMO regime, the data and the path") do
  expect(@packet.filled)
    .to include("01-safety-gate", "03-gmo", "05-data-protection", "07-regulatory-path")
end

Then("the documents only the investigator can write are listed as missing") do
  expect(@packet.missing.map { |doc| doc[:name] })
    .to include("information_sheet", "data_plan", "investigator_cv")
  expect(@packet).not_to be_complete
end

When("I try to assemble a packet for a germline design") do
  project = RbBioLab::Project.new(name: "x", design: { purpose: :research })
  @refusal = begin
    RbBioLab::Safety::Packet.assemble(project, design: { context: :embryo })
    nil
  rescue RbBioLab::SafetyRefusal => e
    e
  end
end

Then("RbBioLab AI refuses, because there is nothing to submit") do
  expect(@refusal).to be_a(RbBioLab::SafetyRefusal)
end
