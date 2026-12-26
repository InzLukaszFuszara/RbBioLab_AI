# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

RSpec.describe RbBioLab::Sequence do
  it "upper-cases and strips whitespace" do
    expect(described_class.new(" acg t\n").to_s).to eq("ACGT")
  end

  it "rejects characters outside the IUPAC alphabet" do
    expect { described_class.new("ACGTX") }
      .to raise_error(RbBioLab::SequenceError, /invalid nucleotide/)
  end

  it "reverse-complements IUPAC codes" do
    expect(described_class.new("ACGTRYKMBV").reverse_complement.to_s).to eq("BVKMRYACGT")
  end

  it "is its own reverse complement twice over" do
    sequence = described_class.new("ACGTTGCAATCG")
    expect(sequence.reverse_complement.reverse_complement).to eq(sequence)
  end

  describe "#gc_content" do
    it "counts G and C" do
      expect(described_class.new("GGCCAATT").gc_content).to eq(0.5)
    end

    it "is zero for an empty sequence" do
      expect(described_class.new("").gc_content).to eq(0.0)
    end
  end

  describe "#subsequence" do
    let(:sequence) { described_class.new("ACGTTGCAATCG", id: "demo") }

    it "returns the half-open range" do
      expect(sequence.subsequence(2, 6).to_s).to eq("GTTG")
    end

    it "keeps the coordinate of the slice in its offset" do
      expect(sequence.subsequence(2, 6).offset).to eq(2)
    end

    it "rejects a range outside the sequence" do
      expect { sequence.subsequence(0, 99) }.to raise_error(RbBioLab::SequenceError, /outside/)
    end

    it "rejects a reversed range" do
      expect { sequence.subsequence(6, 2) }.to raise_error(RbBioLab::SequenceError, /reversed/)
    end
  end

  describe "#melting_temperature" do
    it "uses the Wallace rule up to 13 bases" do
      # 4 G/C at 4 degrees and 4 A/T at 2 degrees.
      expect(described_class.new("GGCCAATT").melting_temperature).to eq(24)
    end

    it "uses the salt-adjusted formula above 13 bases" do
      sequence = described_class.new("ACGTTGCAATCGACGTTGCA")
      expect(sequence.melting_temperature).to be_within(0.01).of(64.9 + ((41.0 * (10 - 16.4)) / 20))
    end
  end

  it "reports the longest homopolymer run" do
    expect(described_class.new("ACTTTTGCAAA").longest_homopolymer).to eq(4)
  end

  it "knows whether it is unambiguous" do
    expect(described_class.new("ACGT")).to be_unambiguous
    expect(described_class.new("ACGN")).not_to be_unambiguous
  end
end
