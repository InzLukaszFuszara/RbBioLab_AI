# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require "rbbiolab"

# DMD exon lengths 45 to 53 of the canonical transcript, in order. These are
# the numbers the Duchenne skipping literature turns on.
DMD_EXONS = [176, 148, 150, 186, 102, 109, 233, 118, 212].freeze

RSpec.describe "the splicing module" do
  def locus(name)
    RbBioLab::IO::Fasta.read(File.expand_path("../../examples/human/#{name}.fa", __dir__)).first
  end

  describe RbBioLab::Splicing::Sites do
    let(:cep290) { locus("human_CEP290_intron26") }

    it "finds the donor consensus with its invariant dinucleotide" do
      report = described_class.scan(cep290)
      expect(report.donors).not_to be_empty
      expect(report.donors).to all(have_attributes(canonical: true))
    end

    it "says how much of the consensus a match keeps rather than scoring it" do
      site = described_class.scan(cep290).donors.first
      expect(site.agreement).to match(/\A\d+ of \d+\z/)
      expect(site.sentence).to include("consensus positions")
    end

    it "scans both strands, and places a minus-strand match on the forward strand" do
      report = described_class.scan(cep290)
      expect(report.sites.map(&:strand).uniq).to contain_exactly(:plus, :minus)
      expect(report.sites.map(&:position)).to all(be_between(0, cep290.to_s.length))
    end

    it "answers for one position whether or not it would pass the scan" do
      site = described_class.at(cep290, 817, kind: :donor)
      expect(site.canonical).to be(false)
      expect(site.matched).to be < 7
    end

    it "says that a match is a place to look and not a splice site" do
      expect(described_class::STANDING_NOTES.join(" ")).to include("not a splice site")
    end

    it "refuses an empty sequence" do
      expect { described_class.scan(RbBioLab::Sequence.new("")) }
        .to raise_error(RbBioLab::SequenceError)
    end
  end

  describe RbBioLab::Splicing::Change do
    let(:reference) { locus("human_CEP290_intron26") }
    let(:allele) { locus("human_CEP290_IVS26") }

    # The published mechanism of Leber congenital amaurosis 10's commonest
    # allele: c.2991+1655A>G makes a splice donor out of a position that was
    # not one, and a cryptic exon goes into the transcript.
    it "reports exactly one donor gained for the CEP290 intron 26 allele" do
      report = described_class.between(reference, allele)
      expect(report.gained.length).to eq(1)
      expect(report.lost).to be_empty
      expect(report.gained.first.kind).to eq(:donor)
      expect(report.gained.first.canonical).to be(true)
    end

    it "shows the same position failing the consensus in the reference" do
      pair = described_class.at(reference, allele, 817, kind: :donor)
      expect(pair[:reference].canonical).to be(false)
      expect(pair[:allele].canonical).to be(true)
    end

    it "answers that nothing moved when the two sequences are the same" do
      expect(described_class.between(reference, reference)).to be_same
    end

    it "says a site gained is not an exon included" do
      expect(described_class::STANDING_NOTES.join(" ")).to include("read from RNA")
    end
  end

  describe RbBioLab::Splicing::Skipping do
    # The commonest Duchenne deletions end at exon 50, and exon 51 is the exon
    # most often targeted for skipping because taking it out as well brings the
    # reading frame back. The arithmetic is the whole of the claim.
    it "reports a deletion of exons 48 to 50 as one base out of frame" do
      plan = described_class.plan(DMD_EXONS, missing: [48, 49, 50], first: 45)
      expect(plan.reads_through?).to be(false)
      expect(plan.shift).to eq(1)
      expect(plan.removed).to eq(397)
    end

    it "reports the frame reading through once exon 51 goes as well" do
      plan = described_class.plan(DMD_EXONS, missing: [48, 49, 50], skip: [51], first: 45)
      expect(plan.reads_through?).to be(true)
      expect(plan.removed).to eq(630)
      expect(plan.summary).to include("whole number of codons")
    end

    it "names the junction the remaining exons form" do
      plan = described_class.plan(DMD_EXONS, missing: [48, 49, 50], skip: [51], first: 45)
      expect(plan.junctions.join(" ")).to include("exon 47 joins exon 52")
    end

    it "shows that skipping breaks a deletion that already read through" do
      intact = described_class.plan(DMD_EXONS, missing: [45, 46, 47], first: 45)
      broken = described_class.plan(DMD_EXONS, missing: [45, 46, 47], skip: [51], first: 45)
      expect(intact.reads_through?).to be(true)
      expect(broken.reads_through?).to be(false)
    end

    it "counts an exon that is both missing and skipped once" do
      plan = described_class.plan(DMD_EXONS, missing: [51], skip: [51], first: 45)
      expect(plan.removed).to eq(233)
      expect(plan.exons.count { |exon| exon.state != :kept }).to eq(1)
    end

    it "refuses an exon number that is not among the lengths given" do
      expect { described_class.plan(DMD_EXONS, skip: [80], first: 45) }
        .to raise_error(RbBioLab::Error, /not among the 9 exons/)
    end

    it "refuses to answer without lengths" do
      expect { described_class.plan([]) }.to raise_error(RbBioLab::Error, /length of each exon/)
    end

    it "says the frame reading through is not a working protein" do
      expect(described_class::STANDING_NOTES.first).to include("not a working protein")
    end
  end
end
