# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require "spec_helper"
require "tmpdir"

RSpec.describe "reproducibility" do
  let(:entries) do
    [{ at: "2026-01-01T00:00:00Z", event: :project_created, name: "HBB correction" },
     { at: "2026-01-02T00:00:00Z", event: :construct_added, name: "pX458-HBB-g3" },
     { at: "2026-01-03T00:00:00Z", event: :experiment_added, title: "editing rate" }]
  end

  describe RbBioLab::Lab::Audit do
    subject(:sealed) { described_class.seal(entries) }

    it "chains the first entry to the genesis digest" do
      expect(sealed.first[:previous]).to eq(described_class::GENESIS)
    end

    it "chains each entry to the one before it" do
      expect(sealed[1][:previous]).to eq(sealed[0][:digest])
    end

    it "verifies an untouched chain" do
      expect(described_class.verify(sealed)).to eq(ok: true, entries: 3)
    end

    it "names the entry where an edited chain breaks" do
      tampered = sealed.dup
      tampered[1] = tampered[1].merge(name: "pX458-HBB-g7")
      expect(described_class.verify(tampered)).to include(ok: false, broken_at: 1)
    end

    it "breaks when an entry is removed, not only when one is edited" do
      expect(described_class.verify(sealed.values_at(0, 2))).to include(ok: false, broken_at: 1)
    end

    it "appends a correction rather than editing the entry it supersedes" do
      corrected = described_class.correction(sealed, supersedes: sealed[1][:digest],
                                                     reason: "wrong tube")
      expect(corrected.length).to eq(4)
      expect(corrected[1]).to eq(sealed[1])
      expect(described_class.verify(corrected)).to include(ok: true)
    end

    it "refuses a correction of an entry that is not in the trail" do
      expect { described_class.correction(sealed, supersedes: "0" * 64, reason: "x") }
        .to raise_error(RbBioLab::Error, /to supersede/)
    end

    it "round-trips through a file" do
      Dir.mktmpdir do |dir|
        path = described_class.write(sealed, File.join(dir, "audit.json"))
        expect(described_class.verify(described_class.read(path))).to include(ok: true)
      end
    end
  end

  describe RbBioLab::Lab::Pipeline do
    subject(:plan) do
      described_class.plan(:amplicon, engine: :nextflow,
                                      containers: { cutadapt: "quay.io/bio/cutadapt@sha256:#{"a" * 64}" })
    end

    it "says that nothing has been executed" do
      expect(plan.executed?).to be(false)
    end

    it "refuses an image pinned by tag, because a tag moves under the record" do
      expect { described_class.plan(:amplicon, engine: :nextflow, containers: { cutadapt: "x:latest" }) }
        .to raise_error(RbBioLab::Error, /pin it by digest/)
    end

    it "lists a tool with no container rather than leaving it out" do
      expect(described_class.container_lines(plan).join(" ")).to match(/minimap2.*not pinned/)
    end

    it "refuses an unknown engine" do
      expect { described_class.plan(:amplicon, engine: :make) }
        .to raise_error(RbBioLab::Error, /unknown workflow engine/)
    end

    it "refuses an unknown pipeline" do
      expect { described_class.plan(:proteomics, engine: :nextflow) }
        .to raise_error(RbBioLab::Error, /unknown pipeline/)
    end

    it "writes a Nextflow workflow, its config and a README" do
      Dir.mktmpdir do |dir|
        paths = described_class.write(plan, dir)
        expect(paths.map { |path| File.basename(path) })
          .to eq(["main.nf", "nextflow.config", "README.md"])
        expect(File.read(paths.first)).to include("nextflow.enable.dsl = 2")
      end
    end

    it "writes a Snakefile for the Snakemake engine" do
      Dir.mktmpdir do |dir|
        snakemake = described_class.plan(:sanger, engine: :snakemake)
        paths = described_class.write(snakemake, dir)
        expect(File.read(paths.first)).to include("rule decompose:")
      end
    end

    it "says in the README that nothing has been executed" do
      expect(described_class.readme_text(plan)).to include("Nothing has been executed")
    end
  end

  describe RbBioLab::Lab::Register do
    subject(:project) do
      RbBioLab::Project.new(name: "HBB correction", gene: "HBB",
                            design: { target: :somatic, cells: :hspc, purpose: :research })
    end

    let(:construct) { project.add_construct(name: "pX458-HBB-g3", kind: :plasmid) }
    let(:experiment) do
      project.add_experiment(construct_id: construct[:id], title: "editing rate")
    end

    it "counts the graph for a dashboard" do
      experiment
      expect(described_class.summary(project))
        .to include(constructs: 1, experiments: 1, conclusions: 0, open: 1)
    end

    it "names an experiment with no conclusion as open, not as an error" do
      experiment
      expect(described_class.gaps(project).map { |gap| gap[:kind] })
        .to include(:experiment_open, :experiment_without_data)
    end

    it "names a construct nothing was done with" do
      experiment
      project.add_construct(name: "pX458-HBB-g7", kind: :plasmid)
      expect(described_class.gaps(project).map { |gap| gap[:subject] }).to include("pX458-HBB-g7")
    end

    it "names a data file attached without a checksum" do
      project.attach_data(experiment_id: experiment[:id], path: "reads.fastq", kind: :fastq)
      expect(described_class.gaps(project).map { |gap| gap[:kind] }).to include(:data_unchecksummed)
    end

    it "names a protocol digest that no version on hand matches" do
      other = RbBioLab::Lab::Protocol.build(name: "other", steps: [{ text: "do the thing" }])
      project.add_experiment(construct_id: construct[:id], title: "with protocol",
                             protocol: "0" * 64)
      expect(described_class.gaps(project, protocols: [other]).map { |gap| gap[:kind] })
        .to include(:protocol_unknown)
    end

    describe ".verify_data" do
      it "reports a file that still matches its checksum, and one that changed" do
        Dir.mktmpdir do |dir|
          path = File.join(dir, "reads.fastq")
          File.write(path, "@r1\nACGT\n+\nIIII\n")
          project.attach_data(experiment_id: experiment[:id], path: "reads.fastq", kind: :fastq,
                              checksum: described_class.checksum(path))
          expect(described_class.verify_data(project, root: dir).first[:status]).to eq(:matches)
          File.write(path, "@r1\nACGA\n+\nIIII\n")
          expect(described_class.verify_data(project, root: dir).first[:status]).to eq(:changed)
        end
      end

      it "reports a missing file as missing rather than as a mismatch" do
        project.attach_data(experiment_id: experiment[:id], path: "gone.fastq", kind: :fastq,
                            checksum: "sha256:#{"b" * 64}")
        Dir.mktmpdir do |dir|
          expect(described_class.verify_data(project, root: dir).first[:status]).to eq(:missing)
        end
      end
    end
  end
end
