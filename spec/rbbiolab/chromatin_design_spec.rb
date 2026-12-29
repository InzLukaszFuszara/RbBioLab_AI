# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require "spec_helper"
require "tmpdir"
require "rbbiolab"

# Chromatin-aware guide design, v2.2.0. The examples hold the promises the
# roadmap made for this version: the chromatin term is its own number beside
# the sequence score, a flagged candidate stays in the table, no efficiency in
# percent is given for cells nobody measured, and ranking for chromatin without
# a cell type is refused.
RSpec.describe RbBioLab::Design::Chromatin do
  let(:scratch) { @scratch }
  let(:sequence) { RbBioLab::Sequence.new("ACGTTGCAGGTTACCAGGTTGG" * 4, id: "locus") }
  let(:guide) { RbBioLab::Design::GuideFinder.new.candidates(sequence, nuclease: :SpCas9).first }

  around do |example|
    Dir.mktmpdir("chromatin-design") do |dir|
      @scratch = dir
      example.run
    end
  end

  def write(name, content)
    path = File.join(scratch, name)
    File.write(path, content)
    path
  end

  def track(name, content, assay:, cell_type: :hspc, graph: false)
    reader = graph ? :read_bed_graph : :read_bed
    RbBioLab::Epigenome::Track.public_send(reader, write(name, content),
                                           cell_type: cell_type, assay: assay,
                                           source: name, evidence: :replicated)
  end

  def open_peak
    track("atac.bed", "chr11\t5000\t6000\tpeak", assay: :atac)
  end

  def assess(**options)
    described_class.assess(guide, cell_type: :hspc, chromosome: "chr11", offset: 5_100, **options)
  end

  it "refuses to read chromatin without a cell type" do
    expect do
      described_class.assess(guide, cell_type: nil, chromosome: "chr11", offset: 5_100,
                                    accessibility: open_peak)
    end.to raise_error(RbBioLab::Error, /refused rather than defaulted/)
  end

  it "refuses a track measured in another biosample" do
    other = track("k562.bed", "chr11\t5000\t6000\tpeak", assay: :atac, cell_type: :k562)
    expect { assess(accessibility: other) }
      .to raise_error(RbBioLab::Error, /different epigenomes/)
  end

  it "leaves an accessible target's term at 1 and raises no flag" do
    reading = assess(accessibility: open_peak)
    expect(reading.term).to eq(1.0)
    expect(reading).not_to be_flagged
    expect(reading.advice).to be_empty
  end

  it "flags a closed target and names the alternatives rather than dropping it" do
    closed = track("closed.bed", "chr11\t90000\t91000\tpeak", assay: :atac)
    reading = assess(accessibility: closed)
    expect(reading).to be_flagged
    expect(reading.term).to be < 1.0
    expect(reading.advice.join(" ")).to include("move the target window", "pre-activate the locus")
  end

  it "says where the cut site sits relative to the nucleosome dyad" do
    nucleosome = track("mnase.bed", "chr11\t5000\t5147\tnuc1", assay: :nucleosome)
    reading = assess(nucleosome: nucleosome)
    expect(reading.dyad_distance).to be_a(Integer)
    expect(reading.claims.join(" ")).to include("Horlbeck")
  end

  it "does not flag a cut site in the linker beside a nucleosome" do
    nucleosome = track("mnase.bed", "chr11\t3000\t3147\tnuc1", assay: :nucleosome)
    reading = assess(nucleosome: nucleosome)
    expect(reading.dyad_distance).to be_nil
    expect(reading.flags).to be_empty
  end

  it "warns about a repressive mark with what to expect, not with a number" do
    mark = track("h3k9me3.bed", "chr11\t4000\t9000\tdomain", assay: :h3k9me3)
    reading = assess(marks: [mark])
    expect(reading.flags.join(" ")).to include("H3K9me3", "low efficiency despite a good sequence score")
    expect(reading.flags.join(" ")).not_to match(/\d+\s?%/)
  end

  it "says methylation does not block SpCas9, and what it does affect" do
    methylation = track("meth.bg", "chr11\t5115\t5116\t90", assay: :wgbs, graph: true)
    reading = assess(methylation: methylation)
    expect(reading.methylated_sites).to eq(1)
    expect(reading.claims.join(" "))
      .to include("not blocked by CpG methylation", "methylation-sensitive restriction enzyme")
  end

  it "names the nucleases whose own recognition is methylation-sensitive" do
    expect(described_class).to be_sensitive(:AceCas9)
    expect(described_class).not_to be_sensitive(:SpCas9)
    expect(described_class.sensitive_nucleases[:AceCas9][:citation]).to include("Nat Commun")
  end

  it "says the term is a heuristic, not a predicted efficiency" do
    reading = assess(accessibility: open_peak)
    expect(reading.claims.join(" "))
      .to include("not a predicted editing efficiency")
    expect(reading.lines.join(" ")).to include("a heuristic, not a predicted efficiency")
  end

  describe "the ranked table" do
    it "carries the chromatin term as its own value beside the sequence score" do
      ranked = RbBioLab.design_guides(sequence, chromatin: { cell_type: :hspc,
                                                             chromosome: "chr11", offset: 5_100,
                                                             accessibility: open_peak })
      entry = ranked.first
      expect(entry[:on_target]).to be_a(Float)
      expect(entry[:chromatin]).to be_a(described_class::Reading)
      expect(entry[:rank_score]).to be_within(1e-9).of(entry[:on_target] * entry[:specificity] *
                                                       entry[:chromatin].term)
    end

    it "keeps every candidate when the chromatin is closed" do
      closed = track("closed.bed", "chr11\t90000\t91000\tpeak", assay: :atac)
      without = RbBioLab.design_guides(sequence)
      with = RbBioLab.design_guides(sequence, chromatin: { cell_type: :hspc, chromosome: "chr11",
                                                           offset: 5_100, accessibility: closed })
      expect(with.length).to eq(without.length)
      expect(with.map { |entry| entry[:chromatin].flagged? }).to all(be(true))
    end

    it "reads no chromatin at all when none was given" do
      expect(RbBioLab.design_guides(sequence).first[:chromatin]).to be_nil
    end
  end
end
