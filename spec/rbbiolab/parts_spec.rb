# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require "tmpdir"
RSpec.describe RbBioLab::Cloning::Structure do
  subject(:structure) { described_class }

  let(:stem) { "GGGCCCAAGC" }
  let(:hairpin_sequence) do
    "#{"ATGCTAGCAT" * 2}#{stem}TTTT#{RbBioLab::Sequence.new(stem).reverse_complement}#{"ATGCTAGCAT" * 2}"
  end

  it "finds a hairpin that was planted, with its stem and loop" do
    hairpin = structure.hairpins(hairpin_sequence).max_by(&:length)
    expect(hairpin.stem).to include(stem)
    expect(hairpin.loop_length).to eq(4)
    expect(hairpin.span).to eq((hairpin.length * 2) + 4)
  end

  it "reports a hairpin once rather than every stem inside it" do
    hairpins = structure.hairpins(hairpin_sequence)
    spans = hairpins.map { |entry| [entry.start, entry.start + entry.span] }
    spans.combination(2).each do |(a_start, a_stop), (b_start, b_stop)|
      nested = b_start >= a_start && b_stop <= a_stop
      expect(nested).to be(false)
    end
  end

  it "finds a maximal direct repeat once, not once per window" do
    text = "ACGTTGCAACGTTGCAACGT" * 3
    repeats = structure.repeats(text)
    longest = repeats.max_by(&:length)
    expect(longest.length).to eq(40)
    expect(repeats.count { |entry| entry.length == longest.length }).to eq(1)
  end

  it "leaves an ordinary coding sequence alone" do
    report = structure.assess("ATGGCTGTGCTGACCGGCAAGTTCGAGCGTTACCATGGACTTACCAGAT")
    expect(report).to be_clean
    expect(report.difficulty).to eq(:easy)
    expect(report.warnings).to be_empty
  end

  it "calls a GC-rich hairpin hard and says why" do
    report = structure.assess("#{"AT" * 20}GGCGGCGGCGGCTTTTGCCGCCGCCGCC#{"AT" * 20}")
    expect(report.difficulty).to eq(:hard)
    expect(report.warnings.first).to match(/GC-rich hairpin/)
  end

  it "reports a long run and an extreme GC window" do
    report = structure.assess(("A" * 30) + ("GC" * 60))
    expect(report.longest_run).to eq(30)
    expect(report.warnings.join).to match(/identical bases/)
    expect(report.extreme_windows).not_to be_empty
  end
end

RSpec.describe RbBioLab::Cloning::Parts do
  subject(:parts) { described_class }

  after { parts.forget_all }

  it "catalogues parts with their source and licence" do
    expect(parts[:U6].kind).to eq("promoter")
    expect(parts[:U6].source).to match(/Addgene/)
    expect(parts.of_kind("polyA_signal").map(&:name)).to include(:bGH_polyA, :SV40_polyA)
    expect(parts.all.map(&:licence)).to all(be_a(String))
  end

  it "refuses a part it does not catalogue" do
    expect { parts[:NotAPart] }
      .to raise_error(RbBioLab::UnknownComponentError, /unknown part/)
  end

  it "ships no sequences and says so when one is asked for" do
    expect { parts[:EF1a].sequence }
      .to raise_error(RbBioLab::UnknownComponentError, /ships no part sequences/)
    expect(parts[:EF1a]).not_to be_loaded
  end

  it "takes a sequence the user supplies" do
    parts.load(:loxP, sequence: "ATAACTTCGTATAATGTATGCTATACGAAGTTAT")
    expect(parts[:loxP]).to be_loaded
    expect(parts[:loxP].sequence.length).to eq(34)
  end

  it "refuses a sequence of the wrong length, which is a different part" do
    expect { parts.load(:U6, sequence: "ACGT" * 10) }
      .to raise_error(RbBioLab::FormatError, /should be about 241 bases/)
  end

  it "reads a part from a FASTA file" do
    Dir.mktmpdir do |dir|
      path = File.join(dir, "loxp.fa")
      File.write(path, ">loxP\nATAACTTCGTATAATGTATGCTATACGAAGTTAT\n")
      expect(parts.load(:loxP, path: path).name).to eq(:loxP)
    end
  end

  it "gives an attribution line for each part used" do
    lines = parts.attribution(%i[T2A loxP])
    expect(lines.length).to eq(2)
    expect(lines.first).to include("Szymczak")
  end
end

RSpec.describe RbBioLab::Cloning::Cassette do
  subject(:cassette) { described_class }

  after { RbBioLab::Cloning::Parts.forget_all }

  it "plans a selection cassette from the catalogue alone" do
    plan = cassette.selection(marker: :PuroR)
    expect(plan.layout).to eq("EFS — PuroR — SV40_polyA")
    expect(plan.length).to eq(212 + 600 + 135)
    expect(plan).not_to be_assembled
    expect(plan.warnings.join).to match(/planned but not assembled/)
  end

  it "flanks an excisable cassette with the same site at both ends" do
    plan = cassette.selection(marker: :BlastR, excisable: true)
    expect(plan.elements.first.part.name).to eq(:loxP)
    expect(plan.elements.last.part.name).to eq(:loxP)
  end

  it "says which payload a cassette fits" do
    small = cassette.selection(marker: :BlastR)
    large = cassette.build(promoter: :CAG, cds: :EGFP, marker: :NeoR, linker: :T2A,
                           terminator: :bGH_polyA, enhancer: :WPRE)
    expect(small.fits?(:aav)).to be(true)
    expect(large.fits?(:aav)).to be(false)
    expect(large.fits?(:lentivirus)).to be(true)
    expect(large.warnings.join).to match(/past the \d+ bp an AAV payload leaves/)
  end

  it "asks for a linker when a marker follows the coding sequence" do
    plan = cassette.build(promoter: :EFS, cds: :EGFP, marker: :PuroR, terminator: :SV40_polyA)
    expect(plan.warnings.first).to match(/no linker/)
    linked = cassette.build(promoter: :EFS, cds: :EGFP, marker: :PuroR, linker: :T2A,
                            terminator: :SV40_polyA)
    expect(linked.warnings.join).not_to match(/no linker/)
  end

  it "assembles the bases once every part is loaded" do
    sequences = { loxP: "ATAACTTCGTATAATGTATGCTATACGAAGTTAT",
                  T2A: "GAGGGCAGAGGAAGTCTGCTAACATGCGGTGACGTCGAGGAGAATCCTGGCCCA" }
    sequences.each { |name, text| RbBioLab::Cloning::Parts.load(name, sequence: text) }
    plan = cassette.build(promoter: :loxP, cds: :T2A, terminator: :loxP)
    expect(plan).to be_assembled
    expect(plan.sequence.length).to eq(plan.length)
    expect(plan.sequence.to_s).to start_with(sequences[:loxP])
  end

  it "refuses a payload it does not know" do
    expect { cassette.budget(:electroporation) }
      .to raise_error(RbBioLab::UnknownComponentError, /unknown payload/)
  end
end
