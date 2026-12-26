# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require "tmpdir"

RSpec.describe RbBioLab::IO do
  describe RbBioLab::IO::Fasta do
    it "reads the example target" do
      records = described_class.read(File.join(EXAMPLES, "HBB_exon1.fa"))
      expect(records.length).to eq(1)
      expect(records.first.id).to eq("HBB_exon1")
      expect(records.first.description).to match(/haemoglobin subunit beta/)
      expect(records.first.length).to eq(300)
    end

    it "reads several records" do
      records = described_class.parse(">a one\nACGT\nACGT\n>b two\nTTTT\n")
      expect(records.map(&:id)).to eq(%w[a b])
      expect(records.first.to_s).to eq("ACGTACGT")
    end

    it "rejects text that is not FASTA" do
      expect { described_class.parse("ACGT\n") }
        .to raise_error(RbBioLab::FormatError, /not FASTA/)
    end

    it "round-trips through dump and parse" do
      original = described_class.parse(">a desc\n#{"ACGT" * 40}\n")
      expect(described_class.parse(described_class.dump(original))).to eq(original)
    end

    it "writes the records to a file" do
      Dir.mktmpdir do |dir|
        path = File.join(dir, "out.fa")
        count = described_class.write(path, [RbBioLab::Sequence.new("ACGT", id: "x")])
        expect(count).to eq(1)
        expect(File.read(path)).to eq(">x\nACGT\n")
      end
    end
  end

  describe RbBioLab::IO::Genbank do
    let(:text) do
      <<~GENBANK
        LOCUS       pDEMO                  40 bp    DNA     circular SYN 26-DEC-2026
        DEFINITION  Demonstration construct.
        FEATURES             Location/Qualifiers
             promoter        1..10
                             /label="U6"
             CDS             complement(11..40)
                             /gene="EGFP"
                             /product="enhanced GFP"
        ORIGIN
                1 acgttgcaat cgaaggctta cgttgcaatc taaggttttt
        //
      GENBANK
    end

    it "reads the locus, definition and topology" do
      record = described_class.parse(text)
      expect(record.locus).to eq("pDEMO")
      expect(record.definition).to eq("Demonstration construct.")
      expect(record).to be_circular
    end

    it "reads the sequence without the line numbers" do
      record = described_class.parse(text)
      expect(record.sequence.to_s).to eq("ACGTTGCAATCGAAGGCTTACGTTGCAATCTAAGGTTTTT")
    end

    it "reads features with 0-based half-open coordinates and strand" do
      features = described_class.parse(text).features
      expect(features.map(&:kind)).to eq(%w[promoter CDS])
      expect(features.first.start).to eq(0)
      expect(features.first.stop).to eq(10)
      expect(features.last.strand).to eq(:minus)
    end

    it "reads feature qualifiers" do
      features = described_class.parse(text).features
      expect(features.first.name).to eq("U6")
      expect(features.last.name).to eq("EGFP")
    end

    it "rejects text that is not GenBank" do
      expect { described_class.parse("ACGT") }
        .to raise_error(RbBioLab::FormatError, /not GenBank/)
    end
  end
end
