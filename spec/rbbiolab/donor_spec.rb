# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

RSpec.describe RbBioLab::CodonTable do
  it "translates in every frame and drops a partial codon" do
    expect(described_class.translate("ATGGCTTAAG")).to eq("MA*")
    expect(described_class.translate("GATGGCTTAA", frame: 1)).to eq("MA*")
    expect(described_class.translate("NNNATG")).to eq("XM")
  end

  it "refuses a frame outside 0, 1, 2" do
    expect { described_class.translate("ATG", frame: 3) }.to raise_error(RbBioLab::SequenceError)
  end

  it "knows the synonyms of a codon, most used first" do
    expect(described_class.synonyms("CTA")).to start_with("CTG")
    expect(described_class.synonyms("ATG")).to be_empty
    expect(described_class.synonyms("NNN")).to be_empty
  end

  it "agrees with itself about stops and preferences" do
    expect(described_class::STOP_CODONS).to contain_exactly("TAA", "TAG", "TGA")
    expect(described_class.stop?("tga")).to be(true)
    expect(described_class.preferred("L")).to eq("CTG")
  end

  it "gives every codon an amino acid and a usage figure" do
    expect(described_class::CODONS.size).to eq(64)
    described_class::CODONS.each_key do |codon|
      expect(described_class.usage(codon)).to be_between(0.01, 1.0)
    end
  end

  it "has usage figures that sum to one per amino acid" do
    described_class::BY_AMINO_ACID.each_value do |codons|
      total = codons.sum { |codon| described_class.usage(codon) }
      expect(total).to be_within(0.02).of(1.0)
    end
  end
end

RSpec.describe RbBioLab::Design::Donor do
  subject(:donor) { described_class }

  let(:locus) do
    RbBioLab::Sequence.new("ATGGCTGTGCTGACCGGCAAGTTCGAGCGT" * 40, id: "cds-locus")
  end
  let(:cds) { 0...locus.length }
  let(:guide) do
    RbBioLab::Design::GuideFinder.new.candidates(locus).find { |candidate| candidate.cut_site > 300 }
  end

  describe "format choice" do
    it "picks the cheapest format the edit fits in" do
      expect(donor.format_for(donor.substitution(position: 10, to: "A"))).to eq(:ssodn)
      expect(donor.format_for(donor.insertion(position: 10, sequence: "A" * 300))).to eq(:dsdna)
      expect(donor.format_for(donor.insertion(position: 10, sequence: "A" * 2_500))).to eq(:plasmid)
    end

    it "honours a format the caller names, and refuses one it does not know" do
      plan = donor.design(locus, guide: guide, edit: donor.substitution(position: guide.cut_site, to: "A"),
                                 format: :aav)
      expect(plan.format.name).to eq(:aav)
      expect do
        donor.design(locus, guide: guide, edit: donor.substitution(position: 1, to: "A"), format: :mrna)
      end
        .to raise_error(ArgumentError, /unknown donor format/)
    end
  end

  describe "homology arms" do
    let(:edit) { donor.substitution(position: guide.cut_site + 8, to: "A") }

    it "gives a single-stranded oligo asymmetric arms around the cut" do
      plan = donor.design(locus, guide: guide, edit: edit)
      widths = [plan.left_arm.length, plan.right_arm.length].sort
      expect(widths).to eq(described_class::ASYMMETRIC_ARMS.values.sort)
    end

    it "puts the long arm on the PAM-proximal side" do
      plan = donor.design(locus, guide: guide, edit: edit)
      pam_right = guide.pam_range.first >= guide.cut_site
      long = pam_right ? plan.right_arm : plan.left_arm
      expect(long.length).to eq(described_class::ASYMMETRIC_ARMS[:proximal])
    end

    it "gives every other format symmetric arms, and honours an override" do
      plan = donor.design(locus, guide: guide, edit: edit, format: :dsdna)
      expect(plan.left_arm.length).to eq(plan.right_arm.length)
      expect(plan.left_arm.length).to eq(described_class::FORMATS[:dsdna].arm)
      expect(donor.design(locus, guide: guide, edit: edit, arm: 40).left_arm.length).to eq(40)
    end
  end

  describe "the donor sequence" do
    it "spells the repaired allele, in the sense it is ordered" do
      edit = donor.substitution(position: guide.cut_site + 8, to: "A")
      plan = donor.design(locus, guide: guide, edit: edit, format: :plasmid)
      expected = locus.to_s.dup
      expected[edit.position] = "A"
      plan.blocking.each { |block| expected[block.position] = block.to }
      body = RbBioLab::Sequence.new(plan.sequence.to_s)
      sense = plan.strand == :minus ? body.revcomp.to_s : body.to_s
      expect(expected).to include(sense)
    end

    it "carries an insertion between the arms" do
      insert = "GGATCCGGAGGATCCGGA"
      plan = donor.design(locus, guide: guide,
                                 edit: donor.insertion(position: guide.cut_site, sequence: insert),
                                 format: :plasmid)
      expect(plan.insert_length).to eq(insert.length)
      expect(plan.sequence.to_s).to include(insert)
      expect(plan.length).to eq(plan.left_arm.length + insert.length + plan.right_arm.length)
    end

    it "removes the deleted bases" do
      plan = donor.design(locus, guide: guide, edit: donor.deletion(position: guide.cut_site, span: 9),
                                 format: :plasmid, arm: 30)
      expect(plan.length).to eq(60)
      expect(plan.sequence.to_s).to eq(plan.left_arm.to_s + plan.right_arm.to_s)
    end
  end

  describe "blocking the cut site" do
    let(:edit) { donor.substitution(position: guide.cut_site + 10, to: "A") }

    it "changes the PAM or the seed, and says which" do
      plan = donor.design(locus, guide: guide, edit: edit, cds: cds)
      expect(plan.blocking).not_to be_empty
      expect(plan.blocking.map(&:target).uniq - %i[pam seed]).to be_empty
    end

    it "keeps every blocking change silent inside a coding sequence" do
      plan = donor.design(locus, guide: guide, edit: edit, cds: cds)
      plan.blocking.each do |block|
        before = RbBioLab::CodonTable.translate(locus.to_s)
        after = locus.to_s.dup.tap { |text| text[block.position] = block.to }
        expect(RbBioLab::CodonTable.translate(after)).to eq(before)
        expect(block.silent).to be(true)
      end
    end

    it "blocks freely outside a coding sequence" do
      plan = donor.design(locus, guide: guide, edit: edit)
      expect(plan.blocking.first.rationale).to eq("outside the coding sequence")
    end

    it "asks for no block when the edit itself breaks the site" do
      plan = donor.design(locus, guide: guide,
                                 edit: donor.substitution(position: guide.pam_range.first + 1, to: "A"))
      expect(plan.blocking).to be_empty
      expect(plan.warnings).not_to include(/re-cut|again/)
    end

    it "warns when nothing can block the site" do
      allow(described_class::Blocking).to receive_messages(pam_blocks: [], seed_blocks: [])
      plan = donor.design(locus, guide: guide, edit: edit)
      expect(plan).to be_recut_risk
      expect(plan.warnings.first).to match(/cut the repaired allele again/)
    end
  end

  describe "warnings" do
    it "reports a frameshift inside the coding sequence" do
      plan = donor.design(locus, guide: guide, cds: cds,
                                 edit: donor.insertion(position: guide.cut_site, sequence: "AT"))
      expect(plan.warnings).to include(/shifts the reading frame/)
    end

    it "says nothing about frame when the insertion is a whole codon" do
      plan = donor.design(locus, guide: guide, cds: cds,
                                 edit: donor.insertion(position: guide.cut_site, sequence: "ATG"))
      expect(plan.warnings).not_to include(/reading frame/)
    end

    it "reports an edit that lands on an exon boundary" do
      edit = donor.substitution(position: guide.cut_site, to: "A")
      plan = donor.design(locus, guide: guide, edit: edit, splice_sites: [edit.position + 2])
      expect(plan.warnings).to include(/exon boundary/)
    end

    it "reports a donor past the format's synthesis limit" do
      plan = donor.design(locus, guide: guide, format: :ssodn,
                                 edit: donor.insertion(position: guide.cut_site, sequence: "A" * 150))
      expect(plan.warnings).to include(/past the 200 this format carries/)
    end

    it "reports arms the locus is too short for" do
      short = RbBioLab::Sequence.new(locus.to_s[0, 120])
      candidate = RbBioLab::Design::GuideFinder.new.candidates(short).first
      plan = donor.design(short, guide: candidate, format: :plasmid,
                                 edit: donor.substitution(position: candidate.cut_site, to: "A"))
      expect(plan.warnings).to include(/too short for full homology arms/)
    end
  end

  describe "the order line" do
    it "describes each chemistry in the terms a vendor uses" do
      edit = donor.substitution(position: guide.cut_site, to: "A")
      orders = %i[ssodn dsdna plasmid aav].map do |format|
        donor.design(locus, guide: guide, edit: edit, format: format).order
      end
      expect(orders[0]).to match(/nt single-stranded oligo/)
      expect(orders[1]).to match(/double-stranded fragment/)
      expect(orders[2]).to match(/sequence-verified plasmid/)
      expect(orders[3]).to match(/between the ITRs/)
    end
  end
end
