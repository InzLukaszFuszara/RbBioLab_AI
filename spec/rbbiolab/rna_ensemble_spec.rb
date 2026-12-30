# frozen_string_literal: true

require "spec_helper"

# The partition function and the pair probabilities, checked against the one
# answer that needs no algorithm: every structure of a short RNA, enumerated
# and weighted one by one.
RSpec.describe RbBioLab::Model::Ensemble do
  let(:hairpin) { "GGGAAACCCUUUGGGAAACCC" }
  let(:scaffold) do
    "GUUUUAGAGCUAGAAAUAGCAAGUUAAAAUAAGGCUAGUCCGUUAUCAACUUGAAAAAGUGGCACCGAGUCGGUGC"
  end
  let(:table) { RbBioLab::Model::Energetics::RNA_RNA }

  # Every structure of a subsequence, as a list of pairs, built the way the
  # recursion is not allowed to: by trying each pair in turn.
  def structures(rna, from, to)
    return [[]] if to - from < RbBioLab::Model::Folding::MIN_LOOP + 1

    result = structures(rna, from + 1, to).dup
    ((from + RbBioLab::Model::Folding::MIN_LOOP + 1)..to).each do |right|
      next unless RbBioLab::Model::Folding.pair?(rna[from], rna[right])

      structures(rna, from + 1, right - 1).each do |inner|
        structures(rna, right + 1, to).each { |rest| result << ([[from, right]] + inner + rest) }
      end
    end
    result
  end

  # The free energy of one structure, from its loops.
  def energy_of(rna, pairs)
    children = loops_of(pairs)
    pairs.sum do |pair|
      case children[pair].length
      when 0
        RbBioLab::Model::Folding.hairpin_energy(pair[1] - pair[0] - 1) +
          RbBioLab::Model::Folding.terminal_penalty(rna, pair[0], pair[1])
      when 1
        described_class::Tables.branch_cost(rna, table, pair, children[pair].first)
      else described_class::Tables.multibranch_cost
      end
    end
  end

  # Which pairs sit directly inside which.
  def loops_of(pairs)
    children = Hash.new { |hash, key| hash[key] = [] }
    stack = []
    pairs.sort_by { |(left, right)| [left, -right] }.each do |pair|
      stack.pop while stack.any? && stack.last[1] < pair[0]
      children[stack.last] << pair if stack.any?
      stack.push(pair)
    end
    children
  end

  # The partition function and every pair's probability, by enumeration.
  def enumerate(rna)
    total = 0.0
    weights = Hash.new(0.0)
    structures(rna, 0, rna.length - 1).each do |pairs|
      weight = described_class.boltzmann(energy_of(rna, pairs))
      total += weight
      pairs.each { |pair| weights[pair] += weight }
    end
    [total, weights.transform_values { |weight| weight / total }]
  end

  describe "the recursion against enumeration" do
    %w[GACUAAACCUGUCC GGGUACUGCAGCCG AGACGCCUACUAACUGUGGA CUAUUGCUGCUACGUUUAAA].each do |rna|
      it "gives #{rna} the partition function and pair probabilities of every structure" do
        expected_total, expected = enumerate(rna)
        tables = described_class::Tables.inside(rna, table)
        probabilities = described_class::Tables.probabilities(rna, table, tables)
        expect(tables[:q][[0, rna.length - 1]]).to be_within(1e-9).of(expected_total)
        expected.each do |pair, probability|
          expect(probabilities[pair] || 0.0).to be_within(1e-9).of(probability)
        end
      end
    end
  end

  describe ".pairing" do
    it "folds a hairpin into the structure the Zuker recursion also finds" do
      pairing = described_class.pairing(hairpin)
      fold = RbBioLab::Model::Folding.mfe(hairpin)
      expect(pairing.centroid).to eq(fold.pairs.sort)
    end

    it "never puts the ensemble above the best single structure" do
      [hairpin, scaffold, "AUGCAUGCAUGCAUGCAUGC"].each do |rna|
        pairing = described_class.pairing(rna)
        expect(pairing.ensemble_energy).to be <= pairing.mfe_energy
      end
    end

    it "keeps every base's pairing probability at one or below" do
      pairing = described_class.pairing(scaffold)
      totals = Hash.new(0.0)
      pairing.probabilities.each do |(left, right), probability|
        totals[left] += probability
        totals[right] += probability
      end
      expect(totals.values.max).to be <= 1.0 + 1e-6
    end

    it "leaves an RNA with no possible pair unfolded and unweighted" do
      pairing = described_class.pairing("AAAAAAAAAAAAAAA")
      expect(pairing.ensemble_energy.abs).to be < 1e-6
      expect(pairing.probabilities).to be_empty
      expect(pairing.unpaired).to all(eq(1.0))
    end

    it "says in a note how much of the ensemble takes the best structure" do
      pairing = described_class.pairing(scaffold)
      expect(pairing.notes.first).to match(/minimum-free-energy structure is taken in/)
      expect(pairing.mfe_frequency).to be_between(0.0, 1.0)
    end

    it "reports a scaffold the single best structure does not describe" do
      pairing = described_class.pairing(scaffold)
      expect(pairing).to be_diverse
      expect(pairing.notes).to include(a_string_matching(/spreads over many structures/))
    end

    it "takes a parameter table of the caller's own and says so" do
      pairing = described_class.pairing(hairpin, stacks: table.transform_values { |v| v - 0.5 })
      expect(pairing.notes).to include(a_string_matching(/supplied by the caller/))
      expect(pairing.ensemble_energy).to be < described_class.pairing(hairpin).ensemble_energy
    end

    it "calls the absolute energies a comparison rather than a measurement" do
      expect(described_class::LIMITS.first).to match(/do not report them as measurements/)
      expect(described_class::LIMITS.join(" ")).to match(/Pseudoknots/)
    end

    it "refuses a sequence longer than the recursion is meant for" do
      expect { described_class.pairing("A" * (described_class::MAX_LENGTH + 1)) }
        .to raise_error(RbBioLab::Error, /folds up to/)
    end

    it "refuses a sequence too short to fold at all" do
      expect { described_class.pairing("GC") }.to raise_error(RbBioLab::Error, /at least/)
    end
  end

  describe ".opening" do
    it "costs nothing to open a window nothing can pair with" do
      opening = described_class.opening("AAAAAAAAAAAAAAA", from: 2, length: 4)
      expect(opening.probability).to eq(1.0)
      expect(opening.energy).to eq(0.0)
      expect(opening.notes).to include(a_string_matching(/open by construction/))
    end

    it "charges for opening a stem and says the window is mostly paired" do
      opening = described_class.opening(hairpin, from: 0, length: 3)
      expect(opening.probability).to be < 0.5
      expect(opening.energy).to be > 0.0
      expect(opening.notes).to include(a_string_matching(/pays for opening it first/))
    end

    it "costs less to open a loop than a stem of the same molecule" do
      loop_open = described_class.opening(hairpin, from: 3, length: 3)
      stem_open = described_class.opening(hairpin, from: 0, length: 3)
      expect(loop_open.energy).to be < stem_open.energy
    end

    it "agrees with the unpaired probability of a single base" do
      pairing = described_class.pairing(hairpin)
      opening = described_class.opening(hairpin, from: 6, length: 1)
      expect(opening.probability).to be_within(1e-4).of(pairing.unpaired[6])
    end

    it "gives the window back in the coordinates a reader uses" do
      opening = described_class.opening(hairpin, from: 4, length: 5)
      expect(opening.window).to eq([5, 9])
    end

    it "refuses a window that runs past the end of the sequence" do
      expect { described_class.opening(hairpin, from: 18, length: 9) }
        .to raise_error(RbBioLab::Error, /past the end/)
    end

    it "refuses an empty window" do
      expect { described_class.opening(hairpin, from: 0, length: 0) }
        .to raise_error(RbBioLab::Error, /at least one base/)
    end

    it "calls an opening energy something other than a binding affinity" do
      expect(described_class::LIMITS.last).to match(/not a binding affinity/)
    end
  end

  describe ".centroid" do
    it "keeps only the pairs taken more often than not" do
      pairs = described_class.centroid({ [0, 10] => 0.9, [1, 9] => 0.4 }, 11)
      expect(pairs).to eq([[0, 10]])
    end

    it "leaves out a pair that crosses one already taken" do
      pairs = described_class.centroid({ [0, 10] => 0.9, [5, 15] => 0.8 }, 16)
      expect(pairs).to eq([[0, 10]])
    end
  end

  describe ".unpaired_probabilities" do
    it "reads an unpaired probability off the pairs" do
      unpaired = described_class.unpaired_probabilities({ [0, 5] => 0.75 }, 6)
      expect(unpaired.first).to eq(0.25)
      expect(unpaired.last).to eq(0.25)
      expect(unpaired[2]).to eq(1.0)
    end
  end
end
