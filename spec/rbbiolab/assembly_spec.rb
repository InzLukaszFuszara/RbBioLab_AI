# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

RSpec.describe RbBioLab::Cloning::CodonOptimiser do
  subject(:optimiser) { described_class }

  let(:cds) { "ATGGGATCCCTAGAATTCAAAAAAAAAAAATTATTGGGTTGA" }

  it "refuses a sequence that is not whole codons" do
    expect { optimiser.optimise("ATGG") }.to raise_error(RbBioLab::SequenceError, /whole codons/)
  end

  it "never changes the protein" do
    result = optimiser.optimise(cds, avoid: %i[EcoRI BamHI])
    expect(result).to be_protein_unchanged
    expect(RbBioLab::CodonTable.translate(result.sequence.to_s)).to eq(result.protein)
    expect(result.warnings).not_to include(/changed the protein/)
  end

  it "removes the sites it was told to avoid" do
    result = optimiser.optimise(cds, avoid: %i[EcoRI BamHI])
    expect(result.remaining_sites).to be_empty
    expect(RbBioLab::Cloning::Plasmid.new(result.sequence, circular: false).sites(:EcoRI)).to be_empty
  end

  it "says so when no synonym can remove a site" do
    result = optimiser.optimise("ATGTGGTGA", avoid: %i[NdeI], usage: { "TGG" => 1.0 })
    expect(result.remaining_sites).to be_empty
    blocked = optimiser.optimise("TGGTGG", avoid: [RbBioLab::Cloning::Enzyme[:DpnI]], usage: {})
    expect(blocked.sequence.to_s).to eq("TGGTGG")
  end

  it "moves codons towards human usage" do
    result = optimiser.optimise("CTACTACTACTA")
    expect(result.sequence.to_s).to eq("CTGCTGCTGCTG")
    expect(result.changes.map(&:reason).uniq).to eq([:usage])
    expect(result.changes.first.position).to eq(0)
  end

  it "leaves the codons it was told to keep" do
    result = optimiser.optimise("CTACTACTACTA", keep: [0, 2])
    expect(result.sequence.to_s).to eq("CTACTGCTACTG")
  end

  it "removes sites without touching codon choice when asked only for that" do
    result = optimiser.remove_sites("ATGGAATTCGGG", %i[EcoRI])
    expect(result.sequence.to_s).to eq("ATGGAATTTGGG")
    expect(result.changes.map(&:reason)).to eq([:restriction_site])
  end

  it "warns about GC content and long runs rather than hiding them" do
    result = optimiser.optimise("GCCGCCGCCGCCGCCGCCGCCGCCGCCGCC", usage: {})
    expect(result.warnings.join).to match(/% GC/)
    runs = optimiser.optimise("AAAAAAAAAAAAAAAAAA", usage: {})
    expect(runs.warnings.join).to match(/identical bases/)
  end
end

RSpec.describe RbBioLab::Cloning::Primer do
  subject(:primer) { described_class }

  let(:template) do
    srand(31)
    (1..2_000).map { %w[A C G T].sample }.join
  end

  it "computes a melting temperature from the nearest-neighbour model" do
    value = primer.melting_temperature("GTAAAACGACGGCCAGT")
    expect(value).to be_within(2.0).of(52.0)
    expect(primer.melting_temperature("A")).to eq(0.0)
  end

  it "puts a GC-rich oligo above an AT-rich one of the same length" do
    expect(primer.melting_temperature("GCGCGCGCGCGCGCGCGC"))
      .to be > primer.melting_temperature("ATATATATATATATATAT")
  end

  it "falls with less salt, as the model says it should" do
    expect(primer.melting_temperature("ACGTTGCAACGTTGCAACGT", salt: 0.01))
      .to be < primer.melting_temperature("ACGTTGCAACGTTGCAACGT", salt: 0.2)
  end

  it "designs a primer whose temperature lands in the window" do
    oligo = primer.design(template, start: 100)
    expect(described_class::PURPOSES[:pcr].tm).to cover(oligo.tm)
    expect(described_class::PURPOSES[:pcr].width).to cover(oligo.sequence.length)
  end

  it "reads the minus strand in the sense the primer is ordered" do
    oligo = primer.design(template, start: 500, strand: :minus)
    annealed = RbBioLab::Sequence.new(oligo.sequence.to_s).reverse_complement.to_s
    expect(template).to include(annealed)
    expect(oligo.stop).to eq(501)
  end

  it "carries a tail without counting it as template" do
    oligo = primer.design(template, start: 100, tail: "ggatcc")
    expect(oligo.to_s).to start_with("GGATCC")
    expect(oligo.length).to eq(oligo.sequence.length + 6)
  end

  # The refusal is an RbBioLab::Error rather than an ArgumentError since
  # v3.4.0: a window catches the application's own errors and shows the
  # sentence, and an ArgumentError raised inside a GTK signal handler took the
  # whole process down with it.
  it "refuses a purpose it does not know, and names the ones it knows" do
    expect { primer.design(template, start: 1, purpose: :pyrosequencing) }
      .to raise_error(RbBioLab::UnknownComponentError, /unknown purpose .*known: pcr/)
  end

  it "designs a pair that amplifies the position asked for" do
    pair = primer.pair(template, around: 1_000)
    expect(pair.product_start).to be < 1_000
    expect(pair.product_stop).to be > 1_000
    expect(described_class::PURPOSES[:pcr].product).to cover(pair.product_length)
    expect(pair.tm_difference).to be < 2.0
    expect(pair.warnings).to be_empty
  end

  it "sizes a qPCR product for the read, not for cloning" do
    pair = primer.pair(template, around: 1_000, purpose: :qpcr)
    expect(pair.product_length).to be <= described_class::PURPOSES[:qpcr].product.last
  end

  it "reports the faults of a primer it was forced to make" do
    oligo = primer.design("AAAAAAAAAAAAAAAAAAAAAAAAAAAA", start: 0)
    expect(oligo.warnings.join).to match(/melting temperature/)
    expect(oligo.warnings.join).to match(/GC content/)
    expect(oligo.warnings.join).to match(/no G or C at the 3' end/)
  end
end

RSpec.describe RbBioLab::Cloning::Assembly do
  subject(:assembly) { described_class }

  let(:filler) { "ACGTTGCA" * 80 }
  let(:vector) { RbBioLab::Cloning::Plasmid.new("GAATTC#{filler}GGATCC#{"TTGCAACG" * 60}", name: "pVec") }
  let(:insert) do
    RbBioLab::Cloning::Plasmid.new("GAATTC#{"ATGGCTGTGCTGACCGGCAAGTTCGAGCGT" * 10}GGATCC",
                                   circular: false)
  end

  describe "restriction cloning" do
    it "ligates the insert into the backbone and conserves the bases" do
      plan = assembly.restriction(vector, insert, enzymes: %i[EcoRI BamHI])
      expect(plan).to be_assembled
      expect(plan.warnings).to be_empty
      expect(plan.length).to be_between(insert.length, vector.length + insert.length)
      expect(plan.junctions).to all(include(compatible: true))
    end

    it "puts the insert in the same orientation whichever way it is given" do
      flipped = RbBioLab::Cloning::Plasmid.new(
        RbBioLab::Sequence.new(insert.to_s).reverse_complement.to_s, circular: false
      )
      plan = assembly.restriction(vector, flipped, enzymes: %i[EcoRI BamHI])
      direct = assembly.restriction(vector, insert, enzymes: %i[EcoRI BamHI])
      expect(plan).to be_assembled
      expect(plan.warnings).to be_empty
      expect(plan.length).to eq(direct.length)
      expect(direct.product.to_s * 2).to include(plan.product.to_s)
    end

    it "refuses when an enzyme does not cut the vector exactly once" do
      twice = RbBioLab::Cloning::Plasmid.new("GAATTC#{"AC" * 60}GAATTC#{"TG" * 60}")
      plan = assembly.restriction(twice, insert, enzymes: %i[EcoRI])
      expect(plan).not_to be_assembled
      expect(plan.warnings.first).to match(/cuts the vector 2 times/)
    end

    it "lists the bench protocol in order" do
      plan = assembly.restriction(vector, insert, enzymes: %i[EcoRI BamHI])
      expect(plan.steps.map(&:order)).to eq((1..plan.steps.length).to_a)
      expect(plan.steps.first.action).to eq("Digest")
      expect(plan.steps.last.action).to eq("Transform")
    end
  end

  describe "Golden Gate" do
    let(:backbone) { RbBioLab::Cloning::Plasmid.new("GGTCTCAAGGT#{filler}CAGCTGAGACC", name: "pGG") }
    let(:part) do
      RbBioLab::Cloning::Plasmid.new("GGTCTCACAGC#{"ATGGCTGTGCTGACC" * 10}AGGTTGAGACC",
                                     circular: false)
    end

    it "assembles the parts and removes the enzyme's own sites" do
      plan = assembly.golden_gate(backbone, [part])
      expect(plan).to be_assembled
      expect(plan.product.sites(:BsaI)).to be_empty
      expect(plan.junctions).to all(include(compatible: true))
    end

    it "refuses an enzyme that cuts inside its own site" do
      plan = assembly.golden_gate(backbone, [part], enzyme: :EcoRI)
      expect(plan).not_to be_assembled
      expect(plan.warnings.first).to match(/does not cut outside its site/)
    end

    it "reports an overhang that appears too often to order the parts" do
      twin = RbBioLab::Cloning::Plasmid.new("GGTCTCAAGGT#{"ACGT" * 50}AGGTTGAGACC", circular: false)
      plan = assembly.golden_gate(backbone, [twin])
      expect(plan).not_to be_assembled
      expect(plan.warnings.join).to match(/more than twice|do not ligate/)
    end
  end

  describe "Gibson assembly" do
    it "adds the overlap to the primers and joins the two pieces" do
      plan = assembly.gibson(vector, insert, linearise: :EcoRI)
      expect(plan).to be_assembled
      expect(plan.primers.length).to eq(2)
      expect(plan.primers.first.tail.length).to eq(described_class::GIBSON_OVERLAP)
      expect(plan.product.to_s).to include(insert.to_s)
    end

    it "refuses an overlap the enzymes cannot work over" do
      plan = assembly.gibson(vector, insert, overlap: 5, linearise: :EcoRI)
      expect(plan).not_to be_assembled
      expect(plan.warnings.first).to match(/outside the/)
    end

    it "refuses a vector that is cut more than once" do
      twice = RbBioLab::Cloning::Plasmid.new("GAATTC#{"AC" * 60}GAATTC#{"TG" * 60}")
      expect(assembly.gibson(twice, insert, linearise: :EcoRI).warnings.first)
        .to match(/does not cut the vector exactly once/)
    end
  end
end
