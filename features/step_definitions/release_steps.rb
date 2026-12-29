# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require "json"
require "tmpdir"

When("I ask what can be extended") do
  @points = RbBioLab::Plugins.points
end

Then("every extension point says what it receives and what it must return") do
  expect(@points).to all(satisfy { |point| !point.receives.empty? && !point.returns.empty? })
end

Then("it says what the freeze does not cover") do
  expect(RbBioLab::Plugins::PROMISE.join(" ")).to include("not part of the interface")
end

When("a plug-in declares API version {string}") do |declared|
  @error = begin
    RbBioLab::Plugins.check!(declared)
    nil
  rescue RbBioLab::Error => e
    e
  end
end

Then("it is refused and told which side differs") do
  expect(@error.message).to include("a major version differs")
end

Given("a project file written by an older version") do
  @project_data = { schema_version: 1, id: "p1", name: "Old project", gene: "HBB",
                    design: { "gene" => "HBB" }, constructs: [], experiments: [], audit: [],
                    created_at: Time.now.utc.iso8601 }
end

Given("a project file written by a later version than this one") do
  @project_data = { schema_version: 99, id: "p1", name: "From the future", gene: "HBB",
                    design: {}, constructs: [], experiments: [], audit: [],
                    created_at: Time.now.utc.iso8601 }
end

When("I open it") do
  Dir.mktmpdir do |dir|
    path = File.join(dir, "project.json")
    File.write(path, JSON.pretty_generate(@project_data))
    begin
      @opened = RbBioLab::Project.load(path)
      @error = nil
    rescue RbBioLab::FormatError => e
      @opened = nil
      @error = e
    end
  end
end

Then("it is upgraded and the trail records that the shape changed") do
  expect(@opened.to_h[:schema_version]).to eq(RbBioLab::Project::Upgrade::CURRENT)
  expect(@opened.to_h[:audit].last[:event]).to eq(:schema_upgraded)
end

Then("it refuses and says to upgrade the application") do
  expect(@error.message).to include("Upgrade the application")
end

When("I ask what performance is expected") do
  require_relative "../../spec/bench/run"
  @targets = Bench::TARGETS
end

Then("every measurement the harness takes has a floor") do
  expect(@targets.values).to all(be_positive)
end
