# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

RSpec.describe "annotation and variant formats" do
  describe RbBioLab::IO::Gff3 do
    subject(:annotations) { described_class.read(File.join(EXAMPLES, "HBB_region.gff3")) }

    it "reads genes with their transcripts" do
      gene = annotations.gene("DEMO1")
      expect(gene.name).to eq("DEMO1")
      expect(gene.transcripts.length).to eq(1)
    end

    it "converts 1-based inclusive coordinates to 0-based half-open" do
      gene = annotations.gene("DEMO1")
      expect(gene.start).to eq(29)
      expect(gene.stop).to eq(280)
    end

    it "reads exons, coding parts and the biotype" do
      transcript = annotations.gene("DEMO1").canonical_transcript
      expect(transcript.exons.length).to eq(2)
      expect(transcript.cds.length).to eq(2)
      expect(transcript).to be_coding
      expect(annotations.gene("DEMO1").feature.biotype).to eq("protein_coding")
    end

    it "reads regulatory features" do
      expect(annotations.regulatory.map(&:kind)).to eq(["promoter"])
    end

    it "finds the features overlapping a range" do
      overlapping = annotations.overlapping("11", 0, 40)
      expect(overlapping.map(&:kind)).to include("promoter", "gene")
    end

    it "percent-decodes attribute values" do
      feature = described_class.parse("11\td\tgene\t1\t9\t.\t+\t.\tID=g1;Name=A%2CB\n").features.first
      expect(feature.name).to eq("A,B")
    end

    it "rejects a line that does not have nine columns" do
      expect { described_class.parse("11\tdemo\tgene\t1\t9\n") }
        .to raise_error(RbBioLab::FormatError, /expected 9/)
    end
  end

  describe RbBioLab::IO::Vcf do
    subject(:variants) { described_class.read(File.join(EXAMPLES, "patient_HBB.vcf")) }

    it "reads every record and names the samples" do
      expect(variants.length).to eq(4)
      expect(variants.samples).to eq(["PATIENT01"])
    end

    it "converts 1-based positions to 0-based" do
      expect(variants.records.first.position).to eq(49)
    end

    it "tells a substitution from an insertion" do
      expect(variants.records.first).to be_snv
      expect(variants.records[2]).to be_indel
    end

    it "reads zygosity from the genotype field" do
      expect(variants.records[0].zygosity).to eq(:heterozygous)
      expect(variants.records[1].zygosity).to eq(:homozygous)
    end

    it "reads the allele frequency from INFO" do
      expect(variants.records[1].allele_frequency).to eq(0.002)
    end

    it "selects the records in a range, whatever the chromosome spelling" do
      expect(variants.in_range("chr11", 40, 70).map(&:id)).to eq(%w[rb_demo_1 rb_demo_2])
    end

    it "reads the reference assembly from the header" do
      expect(variants.reference_assembly).to eq("GRCh38")
    end

    it "rejects a file with no column header" do
      expect { described_class.parse("##fileformat=VCFv4.2\n") }
        .to raise_error(RbBioLab::FormatError, /no #CHROM/)
    end
  end
end
