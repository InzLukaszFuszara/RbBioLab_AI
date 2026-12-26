# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

RSpec.describe RbBioLab::Design::VariantOverlay do
  # A guide at 100...120 on the plus strand, so its PAM is 120...123 and its
  # seed region — the 12 PAM-proximal bases — is 108...120.
  let(:guide) do
    RbBioLab::Design::Guide.new(spacer: "GTTGGCCAATCTACTCCCAG", pam: "AGG", start: 100,
                                stop: 120, strand: :plus, nuclease: :SpCas9)
  end

  def variant(position, reference: "A", alternates: ["G"], genotype: "0/1", id: "v1")
    RbBioLab::IO::Vcf::Variant.new(
      chrom: "11", position: position, id: id, reference: reference,
      alternates: alternates, quality: 60.0, filter: "PASS", info: {},
      genotypes: { "S1" => { "GT" => genotype } }
    )
  end

  it "leaves a candidate alone when no variant touches it" do
    assessment = described_class.new([variant(500)], chromosome: "11").assess(guide)
    expect(assessment.status).to eq(:valid)
    expect(assessment).to be_usable
    expect(assessment.reasons).to be_empty
  end

  # A SNP in the PAM is the classic reason a reference-based design cuts nothing
  # in the patient.
  it "invalidates a candidate whose PAM carries a variant" do
    assessment = described_class.new([variant(121)], chromosome: "11").assess(guide)
    expect(assessment.status).to eq(:invalidated)
    expect(assessment.reasons.first).to match(/falls in the PAM/)
    expect(assessment).not_to be_usable
  end

  it "invalidates a candidate whose seed region carries a variant" do
    assessment = described_class.new([variant(110)], chromosome: "11").assess(guide)
    expect(assessment.status).to eq(:invalidated)
    expect(assessment.reasons.first).to match(/seed region/)
  end

  it "marks a PAM-distal variant as altered rather than invalid" do
    assessment = described_class.new([variant(101)], chromosome: "11").assess(guide)
    expect(assessment.status).to eq(:altered)
    expect(assessment).to be_usable
    expect(assessment.reasons.first).to match(/PAM-distal/)
  end

  it "invalidates a candidate when an indel changes the length of the site" do
    assessment = described_class.new([variant(101, reference: "A", alternates: ["AGG"])],
                                     chromosome: "11").assess(guide)
    expect(assessment.status).to eq(:invalidated)
    expect(assessment.reasons.first).to match(/changes the length/)
  end

  it "keeps the worst status when several variants hit one candidate" do
    overlay = described_class.new([variant(101, id: "distal"), variant(110, id: "seed")],
                                  chromosome: "11")
    assessment = overlay.assess(guide)
    expect(assessment.status).to eq(:invalidated)
    expect(assessment.reasons.length).to eq(2)
  end

  it "flags a heterozygous hit as an allele-specific opportunity" do
    assessment = described_class.new([variant(110, genotype: "0/1")], chromosome: "11").assess(guide)
    expect(assessment).to be_allele_specific
  end

  it "does not flag a homozygous hit as allele-specific" do
    assessment = described_class.new([variant(110, genotype: "1/1")], chromosome: "11").assess(guide)
    expect(assessment).not_to be_allele_specific
  end

  it "ignores variants on another chromosome" do
    other = variant(110)
    other.chrom = "7"
    expect(described_class.new([other], chromosome: "11").assess(guide).status).to eq(:valid)
  end

  it "reports every candidate, including the invalidated ones" do
    guides = [guide,
              RbBioLab::Design::Guide.new(spacer: guide.spacer, pam: "AGG", start: 300, stop: 320,
                                          strand: :plus, nuclease: :SpCas9)]
    assessed = described_class.new([variant(121)], chromosome: "11").apply(guides)
    expect(assessed.length).to eq(2)
    expect(assessed.map(&:status)).to eq(%i[invalidated valid])
  end

  it "names the PAM range of a minus-strand candidate correctly" do
    minus = RbBioLab::Design::Guide.new(spacer: guide.spacer, pam: "AGG", start: 100, stop: 120,
                                        strand: :minus, nuclease: :SpCas9)
    expect(minus.pam_range).to eq(97...100)
    expect(minus.seed_range).to eq(100...112)
    assessment = described_class.new([variant(98)], chromosome: "11").assess(minus)
    expect(assessment.reasons.first).to match(/falls in the PAM/)
  end

  it "reports positions one-based, the way users read coordinates" do
    assessment = described_class.new([variant(121)], chromosome: "11").assess(guide)
    expect(assessment.reasons.first).to include("at 122")
  end

  describe "through the design step" do
    let(:target) { RbBioLab::IO::Fasta.read(File.join(EXAMPLES, "HBB_exon1.fa")).first }
    let(:patient) { RbBioLab::IO::Vcf.read(File.join(EXAMPLES, "patient_HBB.vcf")) }

    it "ranks candidates the patient's variants invalidate below the usable ones" do
      ranked = RbBioLab.design_guides(target, variants: patient, chromosome: "11")
      statuses = ranked.map { |entry| entry[:assessment].status }
      expect(statuses.first).to eq(:valid)
      expect(statuses.last).to eq(:invalidated)
      expect(statuses.each_cons(2).all? do |a, b|
        %i[valid altered invalidated].index(a) <= %i[valid altered invalidated].index(b)
      end)
        .to be(true)
    end

    it "keeps the invalidated candidates in the result" do
      ranked = RbBioLab.design_guides(target, variants: patient, chromosome: "11")
      expect(ranked.count { |entry| entry[:assessment].status == :invalidated }).to be > 0
    end
  end
end
