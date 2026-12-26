# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

RSpec.describe RbBioLab::Cloning::Enzyme do
  it "looks an enzyme up by name, however it is spelled" do
    expect(described_class[:ecori].site).to eq("GAATTC")
    expect(described_class["EcoRI"].name).to eq(:EcoRI)
  end

  it "refuses an enzyme it does not know rather than missing a site" do
    expect { described_class[:NotAnEnzyme] }
      .to raise_error(RbBioLab::UnknownComponentError, /unknown restriction enzyme/)
  end

  it "reports the end chemistry each enzyme leaves" do
    expect(described_class[:EcoRI].ends).to eq(:five_prime)
    expect(described_class[:KpnI].ends).to eq(:three_prime)
    expect(described_class[:EcoRV].ends).to eq(:blunt)
    expect(described_class[:EcoRV].overhang).to eq(0)
  end

  it "knows which enzymes cut outside their site" do
    expect(described_class.type_iis.map(&:name)).to include(:BsaI, :BsmBI, :BbsI)
    expect(described_class[:BsaI]).to be_type_iis
    expect(described_class[:EcoRI]).not_to be_type_iis
  end

  it "matches a degenerate site with IUPAC codes" do
    enzyme = described_class[:BstXI]
    expect(enzyme).to be_degenerate
    expect(enzyme.matches?("CCATTTTTTTGG", 0)).to be(true)
    expect(enzyme.matches?("CCATTTTTTTGC", 0)).to be(false)
  end

  it "has a palindromic site for every enzyme that is not Type IIS" do
    described_class.all.reject(&:type_iis?).each do |enzyme|
      next if enzyme.degenerate?

      expect(enzyme).to be_palindromic, "#{enzyme.name} is not palindromic"
    end
  end
end

RSpec.describe RbBioLab::Cloning::Plasmid do
  let(:filler) { "ACGTTGCA" * 80 }
  let(:plasmid) { described_class.new("GAATTC#{filler}GGATCC#{"TTGCAACG" * 60}", name: "pTest") }

  it "reports its shape and size" do
    expect(plasmid.length).to eq(1_132)
    expect(plasmid).to be_circular
    expect(plasmid.to_s_summary).to match(/pTest: 1132 bp, circular/)
  end

  it "reads across the origin when it is circular" do
    expect(plasmid.subsequence(plasmid.length - 2, plasmid.length + 2).length).to eq(4)
    expect(plasmid[plasmid.length]).to eq(plasmid[0])
  end

  it "finds a site that straddles the origin" do
    wrapped = described_class.new("AATTC#{filler}G")
    expect(wrapped.sites(:EcoRI).length).to eq(1)
    expect(described_class.new("AATTC#{filler}G", circular: false).sites(:EcoRI)).to be_empty
  end

  it "finds a Type IIS site on either strand" do
    construct = described_class.new("GGTCTCAAGGT#{filler}GCAGAGACC")
    strands = construct.sites(:BsaI).map(&:strand)
    expect(strands).to contain_exactly(:plus, :minus)
  end

  it "lists the enzymes that cut once and the ones that do not cut" do
    expect(plasmid.unique_cutters.map(&:name)).to include(:EcoRI, :BamHI)
    expect(plasmid.non_cutters.map(&:name)).to include(:NotI, :AscI)
    expect(plasmid.unique_cutters.map(&:name) & plasmid.non_cutters.map(&:name)).to be_empty
  end

  describe "digestion" do
    it "returns the whole construct when nothing cuts it" do
      fragments = plasmid.digest(:NotI)
      expect(fragments.length).to eq(1)
      expect(fragments.first.length).to eq(plasmid.length)
    end

    it "gives one linear fragment from a circular construct cut once" do
      fragments = plasmid.digest(:EcoRI)
      expect(fragments.length).to eq(1)
      expect(fragments.first.length).to eq(plasmid.length)
      expect(fragments.first.left.sequence).to eq("AATT")
    end

    it "conserves every base across a two-enzyme digest" do
      fragments = plasmid.digest(:EcoRI, :BamHI)
      expect(fragments.length).to eq(2)
      expect(fragments.sum(&:length)).to eq(plasmid.length)
    end

    it "gives a linear construct blunt ends where no enzyme cut" do
      linear = described_class.new(plasmid.to_s, circular: false)
      fragments = linear.digest(:EcoRI)
      expect(fragments.first.left).to be_blunt
      expect(fragments.last.right).to be_blunt
      expect(fragments.sum(&:length)).to eq(linear.length)
    end

    it "leaves ends that ligate back together" do
      left, right = plasmid.digest(:EcoRI, :BamHI)
      expect(left.right.compatible_with?(right.left)).to be(true)
      expect(left.left.compatible_with?(right.right)).to be(true)
    end
  end

  describe "open reading frames" do
    let(:coding) do
      described_class.new("GCCACC#{"ATGGCTGTGCTGACCGGCAAGTTCGAGCGT" * 10}TAA#{"TTGCA" * 20}")
    end

    it "finds the frame and translates it" do
      orf = coding.orfs(min_codons: 50).find { |feature| feature.strand == :plus }
      expect(orf.start).to eq(6)
      expect(orf.qualifiers["translation"]).to start_with("MAVLTGKFER")
      expect(orf.qualifiers["translation"]).not_to include("*")
    end

    it "reports one frame per stop codon, not one per internal ATG" do
      plus = coding.orfs(min_codons: 20).select { |feature| feature.strand == :plus }
      expect(plus.map(&:stop).uniq.length).to eq(plus.length)
      expect(plus.length).to eq(1)
    end

    it "keeps every frame inside the construct" do
      coding.orfs(min_codons: 20).each do |feature|
        expect(feature.start).to be_between(0, coding.length)
        expect(feature.stop - feature.start).to be <= coding.length
      end
    end
  end

  it "rotates a circular construct and moves its features with it" do
    annotated = plasmid.with_features(RbBioLab::Cloning::Elements.annotate(plasmid))
    rotated = plasmid.rotate(10)
    expect(rotated.to_s).to eq(plasmid.to_s[10..] + plasmid.to_s[0, 10])
    expect(annotated.rotate(10).features.length).to eq(annotated.features.length)
    expect { described_class.new("ACGT", circular: false).rotate(2) }
      .to raise_error(RbBioLab::FormatError, /linear construct cannot be rotated/)
  end
end

RSpec.describe RbBioLab::Cloning::Elements do
  let(:construct) do
    RbBioLab::Cloning::Plasmid.new(
      "TAATACGACTCACTATAG" \
      "GCCACCATGGCTGTGCTGACC" \
      "ATAACTTCGTATAATGTATGCTATACGAAGTTAT" \
      "AATAAATTTT"
    )
  end

  it "annotates the signatures it recognises, in map order" do
    labels = described_class.annotate(construct).map { |feature| feature.qualifiers["label"] }
    expect(labels).to eq(["T7 promoter", "Kozak sequence", "loxP site", "polyA signal"])
  end

  it "marks a signature too short to trust on its own" do
    polya = described_class.annotate(construct).last
    expect(polya.qualifiers["note"]).to include("short signature, may be chance")
    expect(described_class.chance_hit?(described_class::LIBRARY.last)).to be(false)
  end

  it "finds a signature on the minus strand" do
    reversed = RbBioLab::Cloning::Plasmid.new(
      RbBioLab::Sequence.new("TAATACGACTCACTATAG").reverse_complement.to_s + ("ACGT" * 10)
    )
    hit = described_class.annotate(reversed).first
    expect(hit.strand).to eq(:minus)
    expect(hit.qualifiers["label"]).to eq("T7 promoter")
  end

  it "reports a strandless site once" do
    lox = RbBioLab::Cloning::Plasmid.new("ATAACTTCGTATAATGTATGCTATACGAAGTTAT#{"ACGT" * 10}")
    expect(described_class.annotate(lox).length).to eq(1)
  end
end
