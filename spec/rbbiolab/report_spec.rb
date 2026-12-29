# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require "spec_helper"
require "tmpdir"

RSpec.describe RbBioLab::Lab::Report do
  let(:project) do
    RbBioLab::Project.new(name: "HBB correction", gene: "HBB",
                          design: { target: :somatic, cells: :hspc, purpose: :research })
  end
  let(:construct) { project.add_construct(name: "pX458-HBB-g3", kind: :plasmid) }
  let(:protocol) do
    RbBioLab::Lab::Protocol.build(
      name: "RNP electroporation",
      steps: [{ text: "Thaw the RNP on ice", duration_min: 10, critical: true },
              { text: "Electroporate at 1700 V", duration_min: 5 }]
    )
  end
  let(:experiment) do
    project.add_experiment(construct_id: construct[:id], title: "editing rate",
                           protocol: protocol.digest)
  end
  let(:lineage) do
    lineage = RbBioLab::Lab::Sample::Lineage.new(name: "HEK293T-HBB", cell_type: :hek293t)
    lineage.authenticate(test: :str, result: :match)
    lineage.authenticate(test: :mycoplasma, result: :negative)
    lineage
  end
  let(:passage) { lineage.split(from: lineage.thaw(passage: 8)[:id], ratio: 4) }

  def document(**extra)
    described_class.build(project, experiment_id: experiment[:id], **extra)
  end

  before do
    project.attach_data(experiment_id: experiment[:id], path: "reads.fastq", kind: :fastq,
                        checksum: "sha256:#{"c" * 64}")
    project.conclude(experiment_id: experiment[:id], text: "61.2 % indels in 4,208 reads")
  end

  it "names the sections that have nothing behind them" do
    expect(document.empty_sections).to contain_exactly(:protocol, :sample, :audit)
  end

  it "reports the protocol version that was followed" do
    lines = document(protocol: protocol).section(:protocol)
    expect(lines.first).to include("RNP electroporation v1")
  end

  it "warns when the experiment records another protocol version than the one given" do
    revision = RbBioLab::Lab::Protocol.revise(protocol, steps: [{ text: "Thaw the RNP at 4 °C" }])
    expect(document(protocol: revision).section(:protocol).join(" "))
      .to match(/WARNING: the experiment records protocol/)
  end

  it "reports the doublings and says where the figure comes from" do
    lines = document(lineage: lineage, passage_id: passage[:id]).section(:sample)
    expect(lines.join(" ")).to include("Population doublings since thaw: 2.0 (from the split ratios)")
  end

  it "says when a data file carries no checksum" do
    project.attach_data(experiment_id: experiment[:id], path: "second.fastq", kind: :fastq)
    expect(document.section(:data).last).to include("no checksum")
  end

  it "reports a sealed audit trail as intact" do
    sealed = RbBioLab::Lab::Audit.seal(project.audit)
    expect(document(audit: sealed).section(:audit).first).to include("chain intact")
  end

  it "reports a broken audit chain as a warning" do
    sealed = RbBioLab::Lab::Audit.seal(project.audit)
    sealed[1] = sealed[1].merge(event: :tampered)
    expect(document(audit: sealed).section(:audit).first).to include("WARNING")
  end

  it "carries the research-use-only statement" do
    expect(document.statement).to eq(RbBioLab::Safety::RESEARCH_USE_ONLY)
  end

  describe "HTML" do
    it "writes a self-contained file with every section" do
      Dir.mktmpdir do |dir|
        path = described_class.html(document(protocol: protocol), File.join(dir, "report.html"))
        html = File.read(path)
        expect(html).to start_with("<!DOCTYPE html>")
        described_class::SECTIONS.each_value { |label| expect(html).to include(">#{label}<") }
      end
    end

    it "says in the section itself when nothing is on record" do
      Dir.mktmpdir do |dir|
        html = File.read(described_class.html(document, File.join(dir, "r.html")))
        expect(html).to include("Not on record.")
      end
    end

    it "escapes text rather than letting it into the markup" do
      project.add_experiment(construct_id: construct[:id], title: "<script>alert(1)</script>")
      html = described_class.html_text(
        described_class.build(project, experiment_id: project.experiments.last[:id])
      )
      expect(html).to include("&lt;script&gt;")
      expect(html).not_to include("<script>alert")
    end
  end

  describe "PDF" do
    subject(:bytes) { described_class.pdf_bytes(document(protocol: protocol)) }

    it "starts with a PDF header and ends with the end-of-file marker" do
      expect(bytes).to start_with("%PDF-1.4")
      expect(bytes).to end_with("%%EOF\n")
    end

    it "carries a cross-reference table, so a reader can open it" do
      expect(bytes).to include("xref").and include("startxref")
    end

    it "holds the report's own text" do
      expect(bytes).to include("HBB correction")
    end

    it "writes the file to disk" do
      Dir.mktmpdir do |dir|
        path = described_class.pdf(document, File.join(dir, "report.pdf"))
        expect(File.size(path)).to be > 500
      end
    end
  end

  describe RbBioLab::Lab::Pdf do
    it "wraps a line too long for the page" do
      lines = described_class.wrap("word " * 40, 11)
      expect(lines.length).to be > 1
      expect(lines.map(&:length).max).to be <= 92
    end

    it "starts a new page when the text runs off the bottom" do
      pages = described_class.paginate(Array.new(80) { { text: "a line of the report" } })
      expect(pages.length).to be > 1
    end

    it "replaces a character outside WinAnsi rather than writing invalid bytes" do
      expect(described_class.escape("α-globin")).to match(/\A[\x20-\xFF-]+\z/n)
    end

    it "escapes the parentheses that would end a PDF string" do
      expect(described_class.escape("edit (61 %)")).to eq("edit \\(61 %\\)")
    end
  end
end
