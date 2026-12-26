# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require "spec_helper"
require "tmpdir"

RSpec.describe "bulge-tolerant off-target search" do
  let(:sequence) { RbBioLab::IO::Fasta.read(File.join(EXAMPLES, "HBB_exon1.fa")).first }
  let(:guide) { RbBioLab::Design::GuideFinder.new.candidates(sequence).first }
  let(:spacer) { guide.spacer.to_s }

  # The guide's own site with one extra base dropped into the middle of it:
  # invisible to a mismatch-only scan, a real off-target with a bulge.
  let(:dna_bulge_site) { "#{"T" * 50}#{spacer[0, 10]}A#{spacer[10..]}TGG#{"T" * 50}" }

  # The same site with one of the guide's bases missing.
  let(:rna_bulge_site) { "#{"T" * 50}#{spacer[0, 10]}#{spacer[11..]}TGG#{"T" * 50}" }

  describe RbBioLab::Native do
    it "agrees with its pure-Ruby fallback, alignment for alignment", :both_implementations do
      skip "native library not built" unless NATIVE_AVAILABLE

      [0, 1, 2].each do |budget|
        native = described_class.offtarget_scan_bulge(dna_bulge_site, spacer, 2, budget)
        ruby = described_class.offtarget_scan_bulge(dna_bulge_site, spacer, 2, budget,
                                                    native: false)
        expect(native).to eq(ruby), "bulge budget #{budget}"
      end
    end

    it "agrees with the fallback on a random reference", :both_implementations do
      skip "native library not built" unless NATIVE_AVAILABLE

      random = Random.new(20_261_226)
      reference = Array.new(4_000) { "ACGT"[random.rand(4)] }.join
      probe = reference[1_000, 20]

      expect(described_class.offtarget_scan_bulge(reference, probe, 3, 1))
        .to eq(described_class.offtarget_scan_bulge(reference, probe, 3, 1, native: false))
    end

    it "reports no bulge when none was needed" do
      hits = described_class.offtarget_scan_bulge(sequence.to_s, spacer, 1, 0)

      expect(hits).not_to be_empty
      expect(hits.map { |hit| hit[3] }.uniq).to eq([:none])
    end
  end

  describe RbBioLab::Design::OffTarget do
    it "misses a bulged site without a bulge budget and finds it with one" do
      plain = described_class.scan(guide, dna_bulge_site, max_mismatches: 1)
      bulged = described_class.scan(guide, dna_bulge_site, max_mismatches: 1, max_bulge: 1)

      expect(plain).to be_empty
      expect(bulged.first).to be_bulged
      expect(bulged.first.bulge_kind).to eq(:dna)
      expect(bulged.first.mismatches).to be_zero
      expect(bulged.first.edits).to eq(1)
    end

    it "finds a site that is missing one of the guide's bases" do
      hits = described_class.scan(guide, rna_bulge_site, max_mismatches: 1, max_bulge: 1)

      expect(hits.first.bulge_kind).to eq(:rna)
      expect(hits.first.protospacer.length).to eq(guide.length - 1)
      expect(hits.first.bulge_label).to include("RNA bulge of 1")
    end

    it "scores a bulged site below the same site without the bulge" do
      perfect = described_class.scan(guide, sequence.to_s, max_mismatches: 0).first
      bulged = described_class.scan(guide, dna_bulge_site, max_mismatches: 0, max_bulge: 1).first

      expect(bulged.score).to be < perfect.score
      expect(bulged.score)
        .to be_within(1e-9).of(perfect.score * described_class::BULGE_PENALTY)
    end

    it "aligns a bulged site against the guide before scoring it" do
      hit = described_class.scan(guide, dna_bulge_site, max_mismatches: 0, max_bulge: 1).first
      aligned = described_class.aligned_site(guide, hit.protospacer, hit.strand,
                                             { kind: hit.bulge_kind, size: hit.bulge_size,
                                               offset: hit.bulge_offset })

      expect(aligned.length).to eq(guide.length)
      expect(aligned).to eq(spacer)
    end

    it "finds a bulged site on the minus strand too" do
      reverse = RbBioLab::Sequence.new(dna_bulge_site).reverse_complement.to_s
      hits = described_class.scan(guide, reverse, max_mismatches: 0, max_bulge: 1)

      expect(hits.first.strand).to eq(:minus)
      expect(hits.first.bulge_kind).to eq(:dna)
      expect(hits.first.score).to be_within(1e-9).of(described_class::BULGE_PENALTY)
    end

    it "reports the bulge in the hash form" do
      hit = described_class.scan(guide, dna_bulge_site, max_mismatches: 0, max_bulge: 1).first

      expect(hit.to_h[:bulge]).to include("DNA bulge")
      expect(hit.to_h[:edits]).to eq(1)
    end
  end

  describe "a genome-wide scan" do
    around do |example|
      Dir.mktmpdir do |dir|
        @genome = File.join(dir, "genome.fa")
        File.write(@genome, <<~FASTA)
          >chr1 planted bulge
          #{dna_bulge_site.scan(/.{1,60}/).join("\n")}
          >chr2 the real locus
          #{sequence.to_s.scan(/.{1,60}/).join("\n")}
        FASTA
        example.run
      end
    end

    it "scans every record and says which one a hit came from" do
      found = RbBioLab::Design::OffTarget.scan_file(guide, @genome, max_mismatches: 1,
                                                                    max_bulge: 1)
      records = found.map { |entry| entry[:record] }.uniq

      expect(records).to include("chr1", "chr2")
      expect(found.first[:record]).to eq("chr2")
      expect(found.first[:hit].score).to eq(1.0)
      expect(found.find { |entry| entry[:record] == "chr1" }[:hit]).to be_bulged
    end

    it "reports a hit at its position within its own record" do
      found = RbBioLab::Design::OffTarget.scan_file(guide, @genome, max_mismatches: 0)
      hit = found.find { |entry| entry[:record] == "chr2" }

      expect(hit[:position]).to eq(guide.start)
    end

    it "finds a site that straddles a window boundary and reports it once" do
      windowed = []
      RbBioLab::Design::OffTarget.each_window(@genome, window: 80, overlap: 40) do |record, offset, chunk|
        windowed << [record, offset, chunk.length]
      end
      found = RbBioLab::Design::OffTarget.scan_file(guide, @genome, max_mismatches: 0)
      positions = found.map { |entry| [entry[:record], entry[:position]] }

      expect(windowed.length).to be > 2
      expect(positions).to eq(positions.uniq)
    end

    it "keeps only the best hits when asked for a few" do
      found = RbBioLab::Design::OffTarget.scan_file(guide, @genome, max_mismatches: 2,
                                                                    max_bulge: 1, top: 2)

      expect(found.length).to eq(2)
      expect(found.map { |entry| entry[:hit].score }).to eq(found.map { |entry|
        entry[:hit].score
      }.sort.reverse)
    end
  end
end
