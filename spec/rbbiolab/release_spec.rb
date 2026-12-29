# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require "spec_helper"
require "json"
require "tmpdir"

RSpec.describe "what v1.0.0 freezes" do
  describe RbBioLab::Plugins do
    it "keeps the four points v1.0.0 froze, in the order it froze them" do
      frozen = described_class.points.select { |point| point.frozen_in == "1.0.0" }
      expect(frozen.map(&:name))
        .to eq(%i[scoring repair_outcome reference_data folding_parameters])
      expect(described_class.describe(:scoring).returns).to include("between 0 and 1")
    end

    # Adding a point is what the promise allows: an existing plug-in cannot
    # notice one. Every point added after the freeze still has to say which
    # release froze it, so a plug-in author can tell what they may rely on.
    it "lets a later release add a point, and makes it say when it was frozen" do
      added = described_class.points.reject { |point| point.frozen_in == "1.0.0" }
      expect(added.map(&:name)).to eq(%i[epitope_prediction])
      added.each do |point|
        expect(point.frozen_in).to match(/\A\d+\.\d+\.\d+\z/)
        expect(point.contract).not_to be_empty
      end
    end

    it "accepts a plug-in written against this or an earlier minor version" do
      expect(described_class).to be_compatible("1.0")
      expect(described_class.check!("1.0")).to be true
    end

    it "refuses a plug-in from another major version, and says which side differs" do
      expect(described_class).not_to be_compatible("2.0")
      expect { described_class.check!("2.0") }
        .to raise_error(RbBioLab::Error, /a major version differs/)
    end

    it "refuses one that expects something added after this release" do
      expect { described_class.check!("1.9") }
        .to raise_error(RbBioLab::Error, /newer than this release/)
    end

    it "refuses a version string that is not one" do
      expect { described_class.check!("latest") }
        .to raise_error(RbBioLab::Error, /not a plug-in API version/)
    end

    it "reports what is registered right now" do
      installed = described_class.installed
      expect(installed[:scoring]).to be_an(Array)
      expect(installed[:reference_data].length).to be > 5
    end

    it "says what the freeze does not cover" do
      expect(described_class::PROMISE.join(" ")).to include("are not part of the interface")
      expect(described_class.manifest[:api_version]).to eq("1.0")
    end

    it "refuses a point it has no contract for" do
      expect { described_class.describe(:telepathy) }
        .to raise_error(RbBioLab::Error, /no plug-in point/)
    end
  end

  describe RbBioLab::Project::Upgrade do
    let(:version_one) do
      { schema_version: 1, id: "p1", name: "Old project", gene: "HBB",
        design: { "gene" => "HBB", "context" => "hspc" }, constructs: [], experiments: [],
        audit: [], created_at: Time.now.utc.iso8601 }
    end

    it "upgrades a version 1 file and says what changed" do
      result = described_class.apply(version_one)
      expect(result).to be_upgraded
      expect(result.to).to eq(2)
      expect(result.changes.first).to include("1 to 2")
    end

    it "makes the design's keys survive the round trip through JSON" do
      expect(described_class.apply(version_one).data[:design]).to eq({ gene: "HBB",
                                                                       context: "hspc" })
    end

    it "records which release wrote the file" do
      expect(described_class.apply(version_one).data[:written_by]).to eq(RbBioLab::VERSION)
    end

    it "leaves a current file alone" do
      current = described_class.apply(version_one).data
      expect(described_class.apply(current)).not_to be_upgraded
    end

    it "refuses a file from a later version rather than dropping what it holds" do
      expect { described_class.apply(version_one.merge(schema_version: 99)) }
        .to raise_error(RbBioLab::FormatError, /Upgrade the application/)
    end

    it "refuses a file that is not a project at all" do
      expect { described_class.apply({ hello: "world" }) }
        .to raise_error(RbBioLab::FormatError, /does not look like a project/)
    end

    it "opens an old project file and writes the upgrade into its audit trail" do
      Dir.mktmpdir do |dir|
        path = File.join(dir, "old.rbbiolab.json")
        File.write(path, JSON.pretty_generate(version_one))
        project = RbBioLab::Project.load(path)
        expect(project.design).to eq({ gene: "HBB", context: "hspc" })
        expect(project.to_h[:audit].last[:event]).to eq(:schema_upgraded)
        expect(project.to_h[:schema_version]).to eq(2)
      end
    end

    it "round-trips a project saved by this release" do
      Dir.mktmpdir do |dir|
        path = File.join(dir, "new.rbbiolab.json")
        project = RbBioLab::Project.new(name: "Fresh", gene: "HBB")
        project.save(path)
        reloaded = RbBioLab::Project.load(path)
        expect(reloaded.name).to eq("Fresh")
        expect(reloaded.to_h[:audit].map { |entry| entry[:event] }).not_to include(:schema_upgraded)
      end
    end
  end

  describe "the performance harness" do
    before { require_relative "../../spec/bench/run" }

    it "states a floor for every measurement it takes" do
      expect(Bench::TARGETS.keys).to include(:scan_native_mb_per_s, :scan_ruby_mb_per_s)
      expect(Bench::TARGETS.values).to all(be > 0)
    end

    it "knows when a measurement is below its floor" do
      below = Bench::Measurement.new(name: :scan_native_mb_per_s, value: 0.1, unit: "Mb/s",
                                     target: 1.0, seconds: 1.0, note: "test")
      above = Bench::Measurement.new(name: :scan_native_mb_per_s, value: 4.0, unit: "Mb/s",
                                     target: 1.0, seconds: 1.0, note: "test")
      expect(below).not_to be_met
      expect(above).to be_met
    end

    it "says what it ran on, because a number without a machine means little" do
      expect(Bench.machine).to include(:ruby, :release, :native)
    end
  end
end
