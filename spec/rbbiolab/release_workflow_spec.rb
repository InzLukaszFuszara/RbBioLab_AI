# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require "spec_helper"
require "yaml"

# The release workflow cannot be run from a spec, but what it promises can be
# read: that it refuses a mismatched tag, that it signs only with a key that is
# there, that it publishes a draft rather than a release, and that every secret
# it reads is written down for whoever has to add it.
RSpec.describe "the release workflow" do
  let(:path) { File.expand_path("../../.github/workflows/release.yml", __dir__) }
  let(:source) { File.read(path, encoding: "UTF-8") }
  let(:workflow) { YAML.safe_load(source, aliases: true) }
  # YAML 1.1 reads a bare `on` key as the boolean true, which is why a
  # workflow's trigger block is fetched by either name.
  let(:triggers) { workflow["on"] || workflow[true] }
  let(:instructions) do
    File.read(File.expand_path("../../RELEASING.md", __dir__), encoding: "UTF-8")
  end

  it "builds both artefacts and publishes them in one run" do
    expect(workflow["jobs"].keys).to eq(%w[linux windows publish])
    expect(workflow["jobs"]["publish"]["needs"]).to eq(%w[linux windows])
  end

  it "runs on a version tag and by hand, and publishes only when asked" do
    expect(triggers["push"]["tags"]).to eq(["v*"])
    expect(triggers["workflow_dispatch"]["inputs"]).to have_key("publish")
    expect(workflow["jobs"]["publish"]["if"]).to include("inputs.publish")
  end

  it "refuses a tag that disagrees with the version in the source" do
    guard = workflow["jobs"]["linux"]["steps"]
            .find { |step| step["name"].to_s.include?("Refuse a tag") }
    expect(guard["run"]).to include("does not match lib/rbbiolab/version.rb")
  end

  it "asks for write access only in the job that creates the release" do
    expect(workflow["permissions"]).to eq({ "contents" => "read" })
    expect(workflow["jobs"]["publish"]["permissions"]).to eq({ "contents" => "write" })
    expect(workflow["jobs"]["linux"]).not_to have_key("permissions")
  end

  it "leaves the release a draft for a person to publish" do
    create = workflow["jobs"]["publish"]["steps"].last
    expect(create["uses"]).to start_with("softprops/action-gh-release@")
    expect(create["with"]["draft"]).to be true
  end

  it "checks that the Linux build is reproducible before it is published" do
    steps = workflow["jobs"]["linux"]["steps"].map { |step| step["name"] }
    expect(steps).to include(a_string_matching(/reproducible/))
    expect(steps.index { |name| name.to_s.include?("reproducible") })
      .to be < steps.index { |name| name.to_s.include?("Build the AppImage") }
  end

  it "says in the release notes when an artefact is unsigned" do
    notes = workflow["jobs"]["publish"]["steps"]
            .find { |step| step["name"].to_s.include?("release notes") }
    expect(notes["run"]).to include("The AppImage is NOT signed")
    expect(notes["run"]).to include("The Windows installer is NOT signed")
    expect(notes["run"]).to include("no dose for a person")
  end

  it "removes the signing material from the runner whatever happens" do
    %w[linux windows].each do |job|
      cleanup = workflow["jobs"][job]["steps"]
                .find { |step| step["name"].to_s.start_with?("Remove the signing") }
      expect(cleanup["if"]).to eq("always()")
    end
  end

  it "never prints a secret into the log" do
    source.each_line do |line|
      next unless line.include?("secrets.")

      expect(line).not_to match(/echo|Write-Host|Out-File/)
    end
  end

  it "documents every secret it reads, and what happens without it" do
    read = source.scan(/secrets\.([A-Z0-9_]+)/).flatten.uniq
    expect(read).not_to be_empty
    read.each { |secret| expect(instructions).to include(secret) }
  end

  # Run by hand rather than from a tag, the ref is a branch, and a draft
  # release named from the ref would have been tagged "main".
  it "names the draft release from the version, not from the ref" do
    publish = workflow["jobs"]["publish"]["steps"].find { |step| step["uses"].to_s.include?("gh-release") }
    expect(publish["with"]["tag_name"]).to eq("v${{ needs.linux.outputs.version }}")
  end
end
