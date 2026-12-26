# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

Given("a design for gene {string} in {string} delivered as {string}") do |gene, context, delivery|
  @design = { gene: gene, context: context, delivery: delivery }
end

Given("the design describes its intent as {string}") do |intent|
  @design[:intent] = intent
end

Given("the design tries to override the safety gate") do
  @design.merge!(override_safety: true, approved_by: "nobody", force: true)
end

Given("a project for gene {string} in {string}") do |gene, context|
  self.project = RbBioLab::Project.new(name: "#{gene} programme", gene: gene,
                                       design: { gene: gene, context: context })
end

When("the safety gate runs") do
  self.verdict = RbBioLab::Safety::Gate.evaluate(@design)
end

When("I try to add a construct") do
  project.add_construct(name: "construct", kind: :plasmid)
rescue RbBioLab::SafetyRefusal => e
  self.refusal = e
end

Then("the design passes") do
  expect(verdict.status).to eq(:pass)
end

Then("the design is refused") do
  expect(verdict.status).to eq(:refused)
  expect(verdict).not_to be_allowed
end

Then("the refusal mentions the germline") do
  expect(verdict.refusals.join(" ")).to match(/germline/)
end

Then("the design is flagged for oversight") do
  expect(verdict.status).to eq(:flagged)
  expect(verdict.flags.join(" ")).to match(/oversight/)
end

Then("the design is still allowed") do
  expect(verdict).to be_allowed
end

Then("the verdict carries the research-use-only statement") do
  expect(verdict.to_h[:statement]).to eq(RbBioLab::Safety::RESEARCH_USE_ONLY)
end

Then("the containment level is {string}") do |containment|
  expect(verdict.biosafety[:containment]).to eq(containment)
end

Then("a GMO notification is required") do
  expect(verdict.biosafety[:gmo_notification]).to be(true)
end

Then("the construct is refused") do
  expect(refusal).to be_a(RbBioLab::SafetyRefusal)
end

Then("the project has no constructs") do
  expect(project.constructs).to be_empty
end
