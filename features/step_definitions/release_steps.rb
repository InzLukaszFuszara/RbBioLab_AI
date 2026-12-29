# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require "json"
require "tmpdir"
require "yaml"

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

When("I read the release workflow") do
  @workflow_source = File.read(
    File.expand_path("../../.github/workflows/release.yml", __dir__), encoding: "UTF-8"
  )
  @workflow = YAML.safe_load(@workflow_source, aliases: true)
end

Then("it builds both artefacts and leaves a draft release") do
  expect(@workflow["jobs"].keys).to eq(%w[linux windows publish])
  expect(@workflow["jobs"]["publish"]["steps"].last["with"]["draft"]).to be true
end

Then("it fails a tag that disagrees with the version in the source") do
  guard = @workflow["jobs"]["linux"]["steps"]
          .find { |step| step["name"].to_s.include?("Refuse a tag") }
  expect(guard["run"]).to include("does not match lib/rbbiolab/version.rb")
end

Then("the release notes say when an artefact is unsigned") do
  notes = @workflow["jobs"]["publish"]["steps"]
          .find { |step| step["name"].to_s.include?("release notes") }
  expect(notes["run"]).to include("NOT signed")
end

Then("every secret it reads is documented for whoever has to add it") do
  instructions = File.read(File.expand_path("../../RELEASING.md", __dir__), encoding: "UTF-8")
  secrets = @workflow_source.scan(/secrets\.([A-Z0-9_]+)/).flatten.uniq
  expect(secrets).not_to be_empty
  secrets.each { |secret| expect(instructions).to include(secret) }
end

When("I read the packaging scripts") do
  @appimage_script = File.read(
    File.expand_path("../../packaging/appimage/build.sh", __dir__), encoding: "UTF-8"
  )
end

Then("the launcher runs the interpreter inside the package") do
  expect(@appimage_script).to include('exec "\$runtime/bin/ruby"')
  expect(@appimage_script).not_to include('exec ruby "')
end

Then("the graphics stack is left to the host") do
  expect(@appimage_script).to include("host_libraries")
  expect(@appimage_script).to include("libvulkan")
end
