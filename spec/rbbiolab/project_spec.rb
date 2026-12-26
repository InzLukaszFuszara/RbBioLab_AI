# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require "tmpdir"

RSpec.describe RbBioLab::Project do
  subject(:project) do
    described_class.new(name: "HBB correction", gene: "HBB",
                        design: { context: :hspc, delivery: "rnp" })
  end

  it "records its creation in the audit trail" do
    expect(project.audit.first[:event]).to eq(:project_created)
  end

  it "links construct, experiment, data and conclusion" do
    construct = project.add_construct(name: "pX458-HBB-g3", kind: :plasmid)
    experiment = project.add_experiment(construct_id: construct[:id], title: "RNP nucleofection")
    project.attach_data(experiment_id: experiment[:id], path: "run1.fastq.gz", kind: :amplicon_ngs)
    project.conclude(experiment_id: experiment[:id], text: "62 % indel, no detectable off-target")

    trace = project.trace(experiment[:id])
    expect(trace[:construct][:name]).to eq("pX458-HBB-g3")
    expect(trace[:data].first[:kind]).to eq(:amplicon_ngs)
    expect(trace[:conclusion][:text]).to match(/62 %/)
    expect(trace[:statement]).to eq(RbBioLab::Safety::RESEARCH_USE_ONLY)
  end

  # KNOWLEDGE.md §5: the gate stands inside the workflow, so a refused design
  # cannot produce a construct at all.
  it "refuses to create a construct for a germline design" do
    germline = described_class.new(name: "refused", gene: "HBB", design: { context: :embryo })
    expect { germline.add_construct(name: "x", kind: :plasmid) }
      .to raise_error(RbBioLab::SafetyRefusal)
    expect(germline.constructs).to be_empty
  end

  it "records the safety status of each construct in the audit trail" do
    project.add_construct(name: "c", kind: :plasmid)
    expect(project.audit.last[:safety_status]).to eq(:pass)
  end

  it "rejects an experiment on an unknown construct" do
    expect { project.add_experiment(construct_id: "nope", title: "t") }
      .to raise_error(RbBioLab::Error, /unknown construct/)
  end

  it "round-trips through JSON" do
    Dir.mktmpdir do |dir|
      construct = project.add_construct(name: "c", kind: :plasmid)
      path = project.save(File.join(dir, "p.rbbiolab.json"))
      loaded = described_class.load(path)

      expect(loaded.name).to eq(project.name)
      expect(loaded.constructs.first[:name]).to eq(construct[:name])
      expect(loaded.audit.length).to eq(project.audit.length)
    end
  end

  it "refuses a project file from an unknown schema version" do
    Dir.mktmpdir do |dir|
      path = File.join(dir, "bad.json")
      File.write(path, '{"schema_version": 99}')
      expect { described_class.load(path) }
        .to raise_error(RbBioLab::FormatError, /schema version/)
    end
  end
end
