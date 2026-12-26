# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require "spec_helper"

RSpec.describe RbBioLab::Design::BaseEditor do
  let(:sequence) { RbBioLab::IO::Fasta.read(File.join(EXAMPLES, "HBB_exon1.fa")).first }
  let(:text) { sequence.to_s }

  it "registers adenine, cytosine and glycosylase editors with their windows" do
    expect(described_class.names).to include(:ABE8e, :BE4max, :CGBE1)
    expect(described_class[:ABE8e].window).to eq(4..8)
    expect(described_class[:ABE8e].conversion).to eq("A→G")
    expect(described_class[:"YE1-BE4"].window.to_a.length).to be < described_class[:BE4max].window.to_a.length
  end

  it "rejects an editor it does not register" do
    expect { described_class[:ABE99] }.to raise_error(RbBioLab::UnknownComponentError, /ABE99/)
  end

  it "finds the editors that make a given change" do
    expect(described_class.for_change("A", "G").map(&:kind).uniq).to eq([:adenine])
    expect(described_class.for_change("C", "G").map(&:name)).to eq([:CGBE1])
    expect(described_class.for_change("A", "T")).to be_empty
  end

  describe ".plan" do
    it "places the target base inside the window of every plan it returns" do
      position = text.index("A", 60)
      plans = described_class.plan(sequence, position: position, from: "A", to: "G")

      expect(plans).not_to be_empty
      plans.each do |plan|
        window = described_class.window_positions(plan.guide, plan.editor)
        expect(window).to include(position)
        expect(plan.window_position).to eq(window.index(position) + plan.editor.window.first)
      end
    end

    it "uses a minus-strand guide for a T→C change, which is A→G on the other strand" do
      position = text.index("T", 60)
      plans = described_class.plan(sequence, position: position, from: "T", to: "C")

      expect(plans).not_to be_empty
      expect(plans.map { |plan| plan.guide.strand }.uniq).to eq([:minus])
      expect(plans.map { |plan| plan.editor.kind }.uniq).to eq([:adenine])
    end

    it "reports nothing for a change no base editor can make" do
      position = text.index("A", 60)
      expect(described_class.plan(sequence, position: position, from: "A", to: "T")).to be_empty
    end

    it "lists every other editable base in the window as a bystander" do
      position = text.index("A", 60)
      plan = described_class.plan(sequence, position: position, from: "A", to: "G").first
      window = described_class.window_positions(plan.guide, plan.editor)
      substrate = described_class::SUBSTRATES.fetch(plan.editor.kind)
      expected = window.reject { |index| index == position }.count do |index|
        base = plan.guide.strand == :plus ? text[index] : described_class.complement(text[index])
        base == substrate
      end

      expect(plan.bystanders.length).to eq(expected)
      expect(plan.bystanders.map(&:position)).not_to include(position)
      expect(plan.clean?).to eq(expected.zero?)
    end

    it "ranks a clean window above one carrying bystanders, all else equal" do
      position = text.index("A", 60)
      plans = described_class.plan(sequence, position: position, from: "A", to: "G")
      scores = plans.map(&:score)

      expect(scores).to eq(scores.sort.reverse)
      clean, dirty = plans.partition(&:clean?)
      expect(clean.map(&:score).max).to be > dirty.map(&:score).max unless clean.empty? || dirty.empty?
    end

    it "refuses a position outside the sequence or a base that is not there" do
      expect { described_class.plan(sequence, position: 10**6, from: "A", to: "G") }
        .to raise_error(RbBioLab::SequenceError, /outside/)
      position = text.index("A", 60)
      expect { described_class.plan(sequence, position: position, from: "C", to: "T") }
        .to raise_error(RbBioLab::SequenceError, /not C/)
    end

    it "warns about the by-products of cytosine editing" do
      plans = described_class.plan(sequence, position: 56, from: "C", to: "T")

      expect(plans).not_to be_empty
      expect(plans.map { |plan| plan.editor.kind }.uniq).to eq([:cytosine])
      expect(plans.first.notes.join(" ")).to include("C→G and small indels")
    end
  end
end

RSpec.describe RbBioLab::Design::PrimeEditor do
  let(:sequence) { RbBioLab::IO::Fasta.read(File.join(EXAMPLES, "HBB_exon1.fa")).first }
  let(:text) { sequence.to_s }

  # The edited plus strand the pegRNA is supposed to produce, worked out here
  # independently of the module under test.
  def edited_plus(edit)
    case edit.kind
    when :substitution then text.dup.tap { |s| s[edit.position] = edit.to }
    when :insertion then text.dup.insert(edit.position, edit.to)
    else text.dup.tap { |edited| edited[edit.position, edit.span] = "" }
    end
  end

  # The strand the pegRNA primes from, for a plan.
  def nicked_strand(plan, plus)
    return plus if plan.guide.strand == :plus

    RbBioLab::Sequence.new(plus).reverse_complement.to_s
  end

  # Where the nick falls on that strand.
  def nick_index(plan)
    plan.guide.strand == :plus ? plan.nick : text.length - plan.nick
  end

  shared_examples "a pegRNA that writes its edit" do |edit_name|
    it "templates exactly the edited sequence after the nick (#{edit_name})" do
      plans = described_class.design(sequence, edit: edit, top: 6)
      expect(plans).not_to be_empty

      plans.each do |plan|
        templated = RbBioLab::Sequence.new(plan.rt_template).reverse_complement.to_s
        wanted = nicked_strand(plan, edited_plus(edit))
        expect(templated).to eq(wanted[nick_index(plan), templated.length]),
                             "#{plan.guide.strand} guide nicking at #{plan.nick}"
      end
    end

    it "anneals the PBS to the bases just before the nick (#{edit_name})" do
      described_class.design(sequence, edit: edit, top: 6).each do |plan|
        annealed = RbBioLab::Sequence.new(plan.pbs).reverse_complement.to_s
        reference = nicked_strand(plan, text)
        expect(annealed).to eq(reference[nick_index(plan) - plan.pbs.length, plan.pbs.length])
      end
    end
  end

  context "with a substitution" do
    let(:edit) { described_class.substitution(position: 70, to: "T", from: text[70]) }

    include_examples "a pegRNA that writes its edit", "substitution"
  end

  context "with an insertion" do
    let(:edit) { described_class.insertion(position: 75, sequence: "ATG") }

    include_examples "a pegRNA that writes its edit", "insertion"
  end

  context "with a deletion" do
    let(:edit) { described_class.deletion(position: 75, length: 4) }

    include_examples "a pegRNA that writes its edit", "deletion"
  end

  it "puts the RT template before the PBS in the 3' extension" do
    plan = described_class.design(sequence, edit: described_class.substitution(position: 70, to: "T"),
                                            top: 1).first

    expect(plan.extension).to eq(plan.rt_template + plan.pbs)
    expect(plan.epeg_extension).to end_with(described_class::MOTIFS[:tevopreQ1][:sequence])
  end

  it "tunes the PBS length to the GC content before the nick" do
    described_class.design(sequence, edit: described_class.substitution(position: 70, to: "T")).each do |plan|
      gc = plan.pbs.count("GC").to_f / plan.pbs.length
      expect(plan.pbs.length).to be_between(described_class::PBS_LENGTHS.first,
                                            described_class::PBS_LENGTHS.last)
      expect(plan.pbs.length).to be <= 11 if gc > 0.65
    end
  end

  it "only offers guides whose nick sits before the edit" do
    plans = described_class.design(sequence, edit: described_class.substitution(position: 70, to: "T"))

    expect(plans).not_to be_empty
    expect(plans.map(&:nick_to_edit)).to all(be >= 0)
    expect(plans.first.nick_to_edit).to be <= described_class::WORKABLE_NICK_DISTANCE.last
  end

  it "warns when the edit is far from the nick and scores such a design lower" do
    plans = described_class.design(sequence, edit: described_class.substitution(position: 70, to: "T"))
    far = plans.find { |plan| plan.nick_to_edit > described_class::WORKABLE_NICK_DISTANCE.last }

    skip "every candidate nick is close to the edit in this locus" if far.nil?
    expect(far.warnings.join(" ")).to include("from the nick")
    expect(far.score).to be < plans.first.score
  end

  it "finds PE3 nicking guides on the other strand within the published window" do
    plan = described_class.design(sequence, edit: described_class.substitution(position: 70, to: "T"),
                                            top: 1).first

    expect(plan.nicking_guides).not_to be_empty
    plan.nicking_guides.each do |nick|
      expect(nick.guide.strand).not_to eq(plan.guide.strand)
      expect(described_class::PE3_WINDOW).to cover(nick.distance)
    end
    expect(plan.pe3).to eq(plan.nicking_guides.first)
  end

  it "marks a nicking guide that covers the edit as PE3b and offers it first" do
    plans = described_class.design(sequence, edit: described_class.substitution(position: 70, to: "T"))
    with_pe3b = plans.find { |plan| plan.nicking_guides.any?(&:pe3b?) }

    expect(with_pe3b).not_to be_nil
    expect(with_pe3b.pe3).to be_pe3b
    expect(with_pe3b.pe3.note).to include("after the edit is written")
    expect(with_pe3b.pe3.guide.protospacer_range).to cover(70)
  end

  it "refuses an edit that does not describe this sequence" do
    expect { described_class.design(sequence, edit: described_class.substitution(position: 10**6, to: "T")) }
      .to raise_error(RbBioLab::SequenceError, /outside/)
    wrong = described_class.substitution(position: 70, to: "T", from: "Z")
    expect { described_class.design(sequence, edit: wrong) }
      .to raise_error(RbBioLab::SequenceError, /not Z/)
  end

  it "serialises a plan for the project record" do
    hash = described_class.design(sequence, edit: described_class.substitution(position: 70, to: "T"),
                                            top: 1).first.to_h

    expect(hash[:pbs_length]).to eq(hash[:pbs].length)
    expect(hash[:edit][:label]).to eq("71#{text[70]}>T")
    expect(hash[:model_version]).to eq(RbBioLab::Design::Scoring::MODEL_VERSION)
  end
end
