# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require_relative "ensemble_tables"

module RbBioLab
  module Model
    # The ensemble of structures an RNA folds into, rather than the single best
    # one Model::Folding returns: the partition function, the probability of
    # each base pair, how often the minimum-free-energy structure itself is
    # taken, and the cost of holding a stretch of the molecule open.
    #
    # This is RbBioLab AI's own implementation of McCaskill's algorithm
    # (Biopolymers 29:1105-1119, 1990) with the outside pass for base-pair
    # probabilities, scored with the same energy functions as the Zuker
    # recursion in Model::Folding. It exists because the ViennaRNA package,
    # which is where these numbers usually come from, may not be redistributed
    # for a fee and needs its authors' agreement for inclusion in a commercial
    # product, so it cannot ride along inside a GPL-3 work.
    #
    # What it is useful for:
    #
    # * **A guide's own structure is an ensemble, not one hairpin.** A spacer
    #   whose minimum-free-energy fold looks harmless can spend most of its
    #   time in another one; the pair probabilities show that and the single
    #   structure does not.
    # * **Accessibility is a free energy**, not a yes or no: Ensemble.opening
    #   gives the work of holding a window unpaired, which is what a target
    #   site costs an incoming strand.
    #
    # What it is not:
    #
    # * The absolute free energies are this parameter set's, and the loop
    #   penalties in it are the project's own, so an ensemble energy is a
    #   comparison between sequences, never a measurement.
    # * No pseudoknot, no G-quadruplex and no coaxial stacking, as in
    #   Model::Folding: a structure outside the recursion has no weight here
    #   either.
    module Ensemble
      # The gas constant, kcal/(mol K).
      GAS_CONSTANT = 0.0019872

      # The temperature these energies are for, in kelvin (37 C).
      TEMPERATURE = 310.15

      # The longest sequence this module folds. The outside pass is cubic in
      # the length and runs in Ruby, so a whole transcript belongs in a tool
      # built for it, not here.
      MAX_LENGTH = 200

      # A pair is drawn into the centroid structure when it is taken more often
      # than not.
      CENTROID = 0.5

      # What an ensemble answer is and is not.
      LIMITS = ["The ensemble free energy and every probability come from this " \
                "parameter set, whose loop penalties are RbBioLab AI's own: compare " \
                "sequences with them, do not report them as measurements.",
                "A probability is over the structures this recursion can build. " \
                "Pseudoknots, G-quadruplexes and coaxial stacking are outside it, so " \
                "they carry no weight rather than a small one.",
                "One molecule folds alone here, at one temperature, with no ions, no " \
                "protein and nothing else in the tube.",
                "An opening energy is the cost of holding a window unpaired in this " \
                "model. It is not a binding affinity: what binds there is a " \
                "hybridisation question, which Model::Energetics answers."].freeze

      # The ensemble of one sequence.
      Pairing = Struct.new(:sequence, :ensemble_energy, :mfe_energy, :mfe_frequency,
                           :probabilities, :unpaired, :centroid, :limits, :notes,
                           keyword_init: true) do
        # The probability of the pair between these two 0-based positions.
        def probability(left, right) = probabilities[[left, right]] || 0.0

        # The pairs taken more often than +threshold+, most probable first.
        def confident(threshold = CENTROID)
          probabilities.select { |_, value| value >= threshold }
                       .sort_by { |_, value| -value }
        end

        # How far the ensemble spreads: the gap between the best structure's
        # energy and the ensemble's, in kcal/mol. A wide gap means the best
        # structure is one of many.
        def spread = (mfe_energy - ensemble_energy).round(2)

        # True when no single structure holds the molecule.
        def diverse? = mfe_frequency < 0.5
      end

      # What it costs to hold a window of the molecule unpaired.
      Opening = Struct.new(:sequence, :from, :width, :probability, :energy, :limits,
                           :notes, keyword_init: true) do
        # How many bases the window covers. The member is called +width+
        # because a Struct member named +length+ overrides Struct#length.
        alias_method :length, :width

        # The 1-based, inclusive window this answer is about.
        def window = [from + 1, from + width]
      end

      module_function

      # :call-seq:
      #   Ensemble.rt -> float
      #
      # RT at this module's temperature, in kcal/mol.
      def rt = GAS_CONSTANT * TEMPERATURE

      # :call-seq:
      #   Ensemble.boltzmann(energy) -> float
      #
      # The Boltzmann weight of a free energy in kcal/mol.
      def boltzmann(energy) = Math.exp(-energy / rt)

      # :call-seq:
      #   Ensemble.pairing(sequence, stacks: nil) -> pairing
      #
      # The partition function of one RNA, with the probability of every base
      # pair, the probability each base is unpaired, the centroid structure and
      # how often the minimum-free-energy structure itself is taken. +stacks+
      # takes a parameter table of your own, keyed as Model::Energetics::RNA_RNA
      # is.
      def pairing(sequence, stacks: nil)
        rna = prepare(sequence)
        table = stacks || Energetics::RNA_RNA
        tables = Tables.inside(rna, table)
        total = tables[:q][[0, rna.length - 1]]
        probabilities = Tables.probabilities(rna, table, tables)
        fold = Folding.mfe(rna, stacks: stacks)
        build_pairing(rna, fold, probabilities, total, stacks)
      end

      # :call-seq:
      #   Ensemble.opening(sequence, from:, length:, stacks: nil) -> opening
      #
      # The cost of holding +length+ bases from the 0-based position +from+
      # unpaired: the probability of the ensemble in which that window makes no
      # pair, and the free energy that probability stands for. This is the
      # accessibility a guide's target site has to offer an incoming strand.
      def opening(sequence, from:, length:, stacks: nil)
        rna = prepare(sequence)
        window = window_for(rna, from, length)
        table = stacks || Energetics::RNA_RNA
        free = Tables.inside(rna, table)[:q][[0, rna.length - 1]]
        held = Tables.inside(rna, table, blocked: window)[:q][[0, rna.length - 1]]
        probability = (held / free).clamp(0.0, 1.0)
        Opening.new(sequence: rna, from: from, width: length,
                    probability: probability.round(6),
                    energy: opening_energy(probability), limits: LIMITS,
                    notes: opening_notes(rna, window, probability)).freeze
      end

      # :call-seq:
      #   Ensemble.unpaired_probabilities(probabilities, size) -> array
      #
      # The probability each 0-based position is unpaired, from the pair
      # probabilities.
      def unpaired_probabilities(probabilities, size)
        paired = Array.new(size, 0.0)
        probabilities.each do |(left, right), value|
          paired[left] += value
          paired[right] += value
        end
        paired.map { |value| (1.0 - value).clamp(0.0, 1.0).round(4) }
      end

      # :call-seq:
      #   Ensemble.centroid(probabilities, size) -> array
      #
      # The pairs taken more often than not, as a structure: the centroid. A
      # pair that crosses one already taken is left out, which the notes say.
      def centroid(probabilities, size)
        taken = Array.new(size, false)
        probabilities.select { |_, value| value > CENTROID }
                     .sort_by { |_, value| -value }
                     .each_with_object([]) do |((left, right), _), pairs|
          next if pairs.any? do |(other_left, other_right)|
            crossing?([left, right], [other_left, other_right])
          end
          next if taken[left] || taken[right]

          taken[left] = taken[right] = true
          pairs << [left, right]
        end.sort
      end

      # True when two pairs cross, which this model cannot hold at once.
      def crossing?(one, other)
        (one[0] < other[0] && other[0] < one[1] && one[1] < other[1]) ||
          (other[0] < one[0] && one[0] < other[1] && other[1] < one[1])
      end

      # :call-seq:
      #   Ensemble.dot_bracket(size, pairs) -> string
      #
      # The centroid as a dot-bracket line.
      def dot_bracket(size, pairs)
        line = Array.new(size, ".")
        pairs.each do |(left, right)|
          line[left] = "("
          line[right] = ")"
        end
        line.join
      end

      # The sequence as this module needs it, with its length checked.
      def prepare(sequence)
        rna = Folding.normalise(sequence)
        raise Error, "give a sequence of at least #{Folding::MIN_LOOP + 2} bases" if
          rna.length < Folding::MIN_LOOP + 2
        if rna.length > MAX_LENGTH
          raise Error, "this module folds up to #{MAX_LENGTH} bases; this one is " \
                       "#{rna.length}"
        end

        rna
      end

      # The positions of a window, checked against the sequence.
      def window_for(rna, from, length)
        raise Error, "give a window of at least one base" if length < 1
        raise Error, "the window runs past the end of the sequence" if
          from.negative? || from + length > rna.length

        (from...(from + length)).to_a
      end

      # The free energy a probability of being open stands for.
      def opening_energy(probability)
        return nil if probability <= 0.0

        (-rt * Math.log(probability)).round(2)
      end

      # The answer, with the numbers the ensemble produced.
      def build_pairing(rna, fold, probabilities, total, stacks)
        frequency = (boltzmann(fold.energy) / total).clamp(0.0, 1.0)
        pairs = centroid(probabilities, rna.length)
        Pairing.new(sequence: rna, ensemble_energy: (-rt * Math.log(total)).round(2),
                    mfe_energy: fold.energy, mfe_frequency: frequency.round(4),
                    probabilities: probabilities.transform_values { |value| value.round(6) },
                    unpaired: unpaired_probabilities(probabilities, rna.length),
                    centroid: pairs, limits: LIMITS,
                    notes: pairing_notes(fold, pairs, frequency, stacks)).freeze
      end

      # What the reader should know about this ensemble.
      def pairing_notes(fold, pairs, frequency, stacks)
        notes = ["The minimum-free-energy structure is taken in " \
                 "#{(frequency * 100).round(1)}% of the ensemble.",
                 "The centroid holds #{pairs.length} pair(s); the best structure holds " \
                 "#{fold.pair_count}."]
        if frequency < 0.5
          notes << "The ensemble spreads over many structures, so the single best one " \
                   "is a poor description of this molecule."
        end
        if pairs.sort != fold.pairs.sort
          notes << "The centroid and the best structure disagree, which is itself the " \
                   "result: neither is the molecule."
        end
        notes << "Stacking parameters were supplied by the caller." if stacks
        notes
      end

      # What the reader should know about an opening energy.
      def opening_notes(rna, window, probability)
        bases = window.map { |position| rna[position] }.join
        notes = ["Window #{window.first + 1}-#{window.last + 1} (#{bases}) is open in " \
                 "#{(probability * 100).round(1)}% of the ensemble."]
        if probability < 0.5
          notes << "This window is mostly paired, so a strand binding here pays for " \
                   "opening it first."
        end
        if probability >= 1.0
          notes << "No pair in this model can reach the window, so it is open by " \
                   "construction rather than by preference."
        end
        notes
      end
    end
  end
end
