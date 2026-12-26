# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

When("I add the construct {string}") do |name|
  @construct = project.add_construct(name: name, kind: :plasmid)
end

When("I run the experiment {string} on it") do |title|
  @experiment = project.add_experiment(construct_id: @construct[:id], title: title)
end

When("I attach the data file {string}") do |path|
  project.attach_data(experiment_id: @experiment[:id], path: path, kind: :amplicon_ngs)
end

When("I conclude {string}") do |text|
  project.conclude(experiment_id: @experiment[:id], text: text)
end

When("I save and reopen the project") do
  Dir.mktmpdir do |dir|
    path = project.save(File.join(dir, "project.rbbiolab.json"))
    self.project = RbBioLab::Project.load(path)
  end
end

Then("the trace links the construct, the data and the conclusion") do
  trace = project.trace(@experiment[:id])
  expect(trace[:construct][:name]).to eq(@construct[:name])
  expect(trace[:data].map { |d| d[:path] }).to eq(["run1.fastq.gz"])
  expect(trace[:conclusion][:text]).to match(/62 %/)
end

Then("the trace carries the research-use-only statement") do
  expect(project.trace(@experiment[:id])[:statement]).to eq(RbBioLab::Safety::RESEARCH_USE_ONLY)
end

Then("the audit trail records every step") do
  expect(project.audit.map { |entry| entry[:event] })
    .to eq(%i[project_created construct_added experiment_added data_attached conclusion_recorded])
end

Then("the reopened project still has the construct") do
  expect(project.constructs.map { |c| c[:name] }).to eq([@construct[:name]])
end
