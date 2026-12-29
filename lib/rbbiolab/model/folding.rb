# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require_relative "../errors"
require_relative "energetics"

module RbBioLab
  module Model
    # Minimum-free-energy folding of an RNA, in this project's own code.
    #
    #   fold = RbBioLab::Model::Folding.mfe("GGGAAACCCUUCGGGAAAGGCACCGAUAA")
    #   fold.structure   # dot-bracket
    #   fold.energy      # kcal/mol under this module's parameter set
    #   fold.pairs       # the base pairs, 0-based
    #
    # The usual way to fold an RNA is ViennaRNA, and here the licence really is
    # the obstacle. The Vienna package permits research, educational and
    # commercial use, but its terms say the package and derived works may not
    # be "redistributed for any fee, other than media costs", and that
    # including it in a commercial product needs the authors' agreement. Those
    # are restrictions the GPL-3 does not allow a combined work to carry, so
    # RbBioLab AI cannot ship it, and an AppImage that quietly bundled it would
    # be distributing something it has no right to distribute.
    #
    # What is implemented here is the algorithm, which is published and nobody's
    # property: the Zuker and Stiegler (1981, Nucleic Acids Res 9:133) dynamic
    # program over V (the best energy with i and j paired) and W (the best
    # energy of the whole subsequence), with traceback.
    #
    # The parameters are a different matter, and this is the part to read
    # before quoting a number. Stacking comes from the measured nearest
    # neighbour set already in Model::Energetics (Xia et al. 1998) and hairpin
    # loop initiation from the published table there (Mathews et al. 1999).
    # Bulge, internal and multibranch loops use this module's own penalties,
    # marked as such in PARAMETERS, because the complete Turner set is not
    # shipped with this project. The consequence is stated on every fold: the
    # structure and the ranking are meaningful, and the absolute free energy is
    # this parameter set's, not a measurement. Where you hold a full parameter
    # table of your own, +mfe+ takes it.
    module Folding
      # The pairs this module allows, Watson-Crick and the GU wobble.
      PAIRS = [%w[A U], %w[U A], %w[G C], %w[C G], %w[G U], %w[U G]].map(&:freeze).freeze

      # The shortest hairpin loop, in unpaired bases.
      MIN_LOOP = 3

      # The largest internal or bulge loop the search considers.
      MAX_INTERNAL = 30

      # This module's own loop parameters, in kcal/mol. They are RbBioLab AI's,
      # not Turner's, and each says so.
      PARAMETERS = {
        hairpin: { source: "Mathews et al. 1999, via Model::Energetics::LOOP_PENALTY",
                   own: false },
        bulge: { init: 3.8, source: "RbBioLab AI's own penalty", own: true },
        internal: { init: 1.7, asymmetry: 0.5, source: "RbBioLab AI's own penalty", own: true },
        multibranch: { closing: 3.4, branch: 0.4, unpaired: 0.0,
                       source: "RbBioLab AI's own affine penalty", own: true },
        terminal_au: { penalty: 0.45, source: "RbBioLab AI's own penalty", own: true },
        extrapolation: { coefficient: 1.75, gas_constant: 0.0019872, temperature: 310.15,
                         source: "Jacobson-Stockmayer form, 1.75 R T ln(n/n0)", own: false }
      }.freeze

      # What a fold is and is not.
      LIMITS = ["The structure and the ranking are this parameter set's best answer; " \
                "the absolute free energy is not a measurement.",
                "Bulge, internal and multibranch penalties are RbBioLab AI's own, " \
                "because the complete Turner set is not shipped with this project.",
                "Pseudoknots, G-quadruplexes and coaxial stacking are outside this " \
                "model, as they are outside the Zuker recursion.",
                "One sequence folds alone here: a guide bound to its target is a " \
                "hybridisation question, which Model::Energetics answers."].freeze

      # A folded RNA.
      Fold = Struct.new(:sequence, :structure, :energy, :pairs, :parameters, :limits, :notes,
                        keyword_init: true) do
        # How many base pairs the structure holds.
        def pair_count = pairs.length

        # The share of bases that are paired.
        def paired_fraction
          sequence.empty? ? 0.0 : ((pairs.length * 2.0) / sequence.length).round(4)
        end

        # True when no pair was worth making.
        def unfolded? = pairs.empty?
      end

      module_function

      # :call-seq:
      #   Folding.mfe(sequence, stacks: nil) -> fold
      #
      # The minimum-free-energy structure. +stacks+ takes a parameter table of
      # your own, keyed as Model::Energetics::RNA_RNA is, so a licensed or
      # locally measured set can be used without this project shipping one.
      def mfe(sequence, stacks: nil)
        rna = normalise(sequence)
        raise Error, "give a sequence of at least #{MIN_LOOP + 2} bases" if
          rna.length < MIN_LOOP + 2

        table = stacks || Energetics::RNA_RNA
        tables = tables_for(rna, table)
        pairs = traceback(rna, tables)
        Fold.new(sequence: rna, structure: dot_bracket(rna.length, pairs),
                 energy: tables[:best][[0, rna.length - 1]].round(2), pairs: pairs,
                 parameters: PARAMETERS, limits: LIMITS,
                 notes: notes_for(pairs, stacks)).freeze
      end

      # :call-seq:
      #   Folding.pair?(left, right) -> boolean
      #
      # True for a pair this model allows.
      def pair?(left, right) = PAIRS.include?([left, right])

      # :call-seq:
      #   Folding.hairpin_energy(length) -> float
      #
      # The initiation penalty of a hairpin loop, from the published table for
      # the lengths it covers and the Jacobson-Stockmayer form beyond them.
      def hairpin_energy(length)
        table = Energetics::LOOP_PENALTY
        return table[length] if table.key?(length)
        return 9.9 if length < MIN_LOOP

        largest = table.keys.max
        table[largest] + extrapolate(length, largest)
      end

      # :call-seq:
      #   Folding.loop_energy(left_unpaired, right_unpaired) -> float
      #
      # The penalty of a bulge (one side unpaired) or an internal loop (both),
      # under this module's own parameters.
      def loop_energy(left_unpaired, right_unpaired)
        total = left_unpaired + right_unpaired
        return 0.0 if total.zero?

        if left_unpaired.zero? || right_unpaired.zero?
          PARAMETERS[:bulge][:init] + extrapolate(total, 1)
        else
          PARAMETERS[:internal][:init] + extrapolate(total, 2) +
            (PARAMETERS[:internal][:asymmetry] * (left_unpaired - right_unpaired).abs)
        end
      end

      # The entropic extrapolation beyond the tabulated loop sizes.
      def extrapolate(length, reference)
        parameters = PARAMETERS[:extrapolation]
        return 0.0 if length <= reference

        parameters[:coefficient] * parameters[:gas_constant] * parameters[:temperature] *
          Math.log(length.to_f / reference)
      end

      # The stacking energy of the pair (i, j) on the pair (i+1, j-1).
      def stack_energy(rna, left, right, table)
        table.fetch("#{rna[left]}#{rna[left + 1]}", 0.0) +
          terminal_penalty(rna, left, right)
      end

      # An AU or GU pair at the end of a helix costs a little, as it does in
      # every nearest-neighbour model.
      def terminal_penalty(rna, left, right)
        return 0.0 if [rna[left], rna[right]].sort == %w[C G]

        PARAMETERS[:terminal_au][:penalty]
      end

      # The V and W tables of the Zuker recursion, and the choice that filled
      # each V cell, which the traceback follows. +paired+ is V (the best
      # energy with i and j paired) and +best+ is W (the best energy of the
      # subsequence however it folds).
      def tables_for(rna, table)
        size = rna.length
        tables = { paired: Hash.new(Float::INFINITY), best: Hash.new(0.0), choices: {} }
        ((MIN_LOOP + 1)...size).each do |span|
          (0...(size - span)).each do |left|
            right = left + span
            fill_paired(rna, table, tables, left, right)
            fill_best(tables, left, right)
          end
        end
        tables
      end

      # The best energy with left and right paired.
      def fill_paired(rna, table, tables, left, right)
        return unless pair?(rna[left], rna[right]) && right - left > MIN_LOOP

        options = [[hairpin_energy(right - left - 1) + terminal_penalty(rna, left, right),
                    [:hairpin]]]
        options.concat(internal_options(rna, table, tables[:paired], left, right))
        options << multibranch_option(tables[:best], left, right)
        best = options.compact.min_by(&:first)
        tables[:paired][[left, right]] = best.first
        tables[:choices][[left, right]] = best.last
      end

      # Every stack, bulge and internal loop this pair could close.
      def internal_options(rna, table, paired, left, right)
        options = []
        ((left + 1)...right).each do |inner_left|
          break if inner_left - left - 1 > MAX_INTERNAL

          ((inner_left + MIN_LOOP + 1)...right).reverse_each do |inner_right|
            next if (inner_left - left - 1) + (right - inner_right - 1) > MAX_INTERNAL
            next if paired[[inner_left, inner_right]] == Float::INFINITY

            options << internal_option(rna, table, paired, [left, right],
                                       [inner_left, inner_right])
          end
        end
        options
      end

      # One stack, bulge or internal loop, with the energy it would cost.
      def internal_option(rna, table, paired, outer, inner)
        left, right = outer
        inner_left, inner_right = inner
        cost = if inner_left == left + 1 && inner_right == right - 1
                 stack_energy(rna, left, right, table)
               else
                 loop_energy(inner_left - left - 1, right - inner_right - 1) +
                   terminal_penalty(rna, left, right)
               end
        [paired[inner] + cost, [:inner, inner_left, inner_right]]
      end

      # Two or more branches inside this pair.
      def multibranch_option(best, left, right)
        ((left + 2)...(right - 1)).filter_map do |split|
          inside = best[[left + 1, split]] + best[[split + 1, right - 1]]
          next if inside >= 0.0

          [inside + PARAMETERS[:multibranch][:closing] +
            (2 * PARAMETERS[:multibranch][:branch]), [:multibranch, split]]
        end.min_by(&:first)
      end

      # The best energy of a subsequence, paired or not.
      def fill_best(tables, left, right)
        best = tables[:best]
        options = [best[[left + 1, right]], best[[left, right - 1]],
                   tables[:paired][[left, right]]]
        ((left + 1)...right).each do |split|
          options << (best[[left, split]] + best[[split + 1, right]])
        end
        best[[left, right]] = [options.min, 0.0].min
      end

      # The pairs of the best structure, read back out of the tables.
      def traceback(rna, tables)
        pairs = []
        stack = [[0, rna.length - 1, :best]]
        until stack.empty?
          left, right, kind = stack.pop
          next if left >= right

          if kind == :best
            walk_best(tables, stack, left, right)
          else
            walk_paired(tables[:choices], pairs, stack, left, right)
          end
        end
        pairs.sort
      end

      # One step of the traceback through W.
      def walk_best(tables, stack, left, right)
        best = tables[:best]
        here = best[[left, right]]
        return stack.push([left + 1, right, :best]) if close?(best[[left + 1, right]], here)
        return stack.push([left, right - 1, :best]) if close?(best[[left, right - 1]], here)
        return stack.push([left, right, :paired]) if close?(tables[:paired][[left, right]], here)

        split = ((left + 1)...right).find do |point|
          close?(best[[left, point]] + best[[point + 1, right]], here)
        end
        return if split.nil?

        stack.push([left, split, :best], [split + 1, right, :best])
      end

      # One step of the traceback through V, which records a pair.
      def walk_paired(choices, pairs, stack, left, right)
        pairs << [left, right]
        choice = choices[[left, right]]
        case choice&.first
        when :inner then stack.push([choice[1], choice[2], :paired])
        when :multibranch
          stack.push([left + 1, choice[1], :best], [choice[1] + 1, right - 1, :best])
        end
      end

      # Two energies the traceback should treat as the same.
      def close?(left, right) = (left - right).abs < 1e-9

      # The structure in dot-bracket notation.
      def dot_bracket(length, pairs)
        line = Array.new(length, ".")
        pairs.each do |left, right|
          line[left] = "("
          line[right] = ")"
        end
        line.join
      end

      # What this particular fold wants said.
      def notes_for(pairs, stacks)
        source = if stacks
                   "the parameter table you supplied"
                 else
                   "this module's parameter set, which is only partly measured"
                 end
        notes = ["Energies come from #{source}."]
        notes << "No pair was worth making: the sequence folds as a single strand here." if
          pairs.empty?
        notes
      end

      # Uppercase RNA, T read as U.
      def normalise(sequence) = sequence.to_s.upcase.tr("T", "U").gsub(/[^ACGU]/, "")
    end
  end
end
