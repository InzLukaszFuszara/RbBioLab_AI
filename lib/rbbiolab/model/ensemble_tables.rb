# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

module RbBioLab
  module Model
    module Ensemble
      # The recursions behind Model::Ensemble: the inside tables of McCaskill's
      # partition function and the outside pass that turns them into base-pair
      # probabilities. They use Model::Folding's energy functions, so the
      # ensemble and the minimum-free-energy structure are scored by one model
      # and can be compared with each other.
      #
      # McCaskill, J. S. (1990) Biopolymers 29:1105-1119.
      module Tables
        module_function

        # :call-seq:
        #   Tables.inside(rna, table, blocked: []) -> hash
        #
        # The inside tables: +qb+ (the weight of every structure in which the
        # two ends of the subsequence pair with each other), +q1+ (the weight
        # of the structures that hold exactly one branch) and +q+ (the
        # subsequence however it folds, including not at all). Positions listed
        # in +blocked+ may not pair, which is how an opening energy is
        # computed.
        def inside(rna, table, blocked: [])
          size = rna.length
          closed = blocked.to_a
          tables = { qb: Hash.new(0.0), q1: Hash.new(0.0),
                     q: Hash.new { |_, key| key[1] < key[0] ? 1.0 : 0.0 } }
          (0...size).each do |span|
            (0...(size - span)).each do |left|
              fill_cell(rna, table, tables, [left, left + span], closed)
            end
          end
          tables
        end

        # One cell of each table, in the order the recursions need: the paired
        # weight first, then the counts that read it.
        def fill_cell(rna, table, tables, span, closed)
          fill_paired(rna, table, tables, span, closed) if span[1] - span[0] > Folding::MIN_LOOP
          fill_single(tables, span)
          fill_exterior(tables, span)
        end

        # qb: the weight of every structure in which left and right pair.
        def fill_paired(rna, table, tables, span, closed)
          left, right = span
          return unless Folding.pair?(rna[left], rna[right])
          return if closed.include?(left) || closed.include?(right)

          weight = Ensemble.boltzmann(Folding.hairpin_energy(right - left - 1) +
                                      Folding.terminal_penalty(rna, left, right))
          weight += enclosed_weight(rna, table, tables, span)
          tables[:qb][span] = weight
        end

        # The weight of everything this pair can enclose: the loops it closes
        # around one nearby branch, the one-branch loops too long for the loop
        # model, and the multibranch loops with two branches or more. A nearby
        # branch is priced at whichever of the two is cheaper, which is what
        # the Zuker recursion in Model::Folding does as well, so the two agree
        # structure by structure.
        def enclosed_weight(rna, table, tables, span)
          left, right = span
          return 0.0 if right - left < 2

          nearby = nearby_branches(rna, table, tables[:qb], span)
          single = tables[:q1][[left + 1, right - 1]]
          branched = tables[:q][[left + 1, right - 1]] - 1.0 - single
          far = [single - nearby[:covered], 0.0].max
          nearby[:weight] + (Ensemble.boltzmann(multibranch_cost) *
                             (far + [branched, 0.0].max))
        end

        # Every stack, bulge and internal loop this pair could close around a
        # branch the loop model can still reach, with the weight of those
        # branches so the longer ones are not counted twice.
        def nearby_branches(rna, table, paired, span)
          left, right = span
          weight = 0.0
          covered = 0.0
          ((left + 1)...right).each do |inner_left|
            break if inner_left - left - 1 > Folding::MAX_INTERNAL

            ((inner_left + Folding::MIN_LOOP + 1)...right).each do |inner_right|
              next if (inner_left - left - 1) + (right - inner_right - 1) >
                      Folding::MAX_INTERNAL
              next if paired[[inner_left, inner_right]].zero?

              covered += paired[[inner_left, inner_right]]
              weight += paired[[inner_left, inner_right]] *
                        Ensemble.boltzmann(branch_cost(rna, table, span,
                                                       [inner_left, inner_right]))
            end
          end
          { weight: weight, covered: covered }
        end

        # The cheaper of the two prices for one enclosed branch.
        def branch_cost(rna, table, outer, inner)
          [loop_cost(rna, table, outer, inner), multibranch_cost].min
        end

        # The energy of the loop between an outer pair and an inner one.
        def loop_cost(rna, table, outer, inner)
          left, right = outer
          inner_left, inner_right = inner
          if inner_left == left + 1 && inner_right == right - 1
            Folding.stack_energy(rna, left, right, table)
          else
            Folding.loop_energy(inner_left - left - 1, right - inner_right - 1) +
              Folding.terminal_penalty(rna, left, right)
          end
        end

        # The flat cost of a multibranch loop, the same affine penalty the
        # Zuker recursion in Model::Folding charges.
        def multibranch_cost
          parameters = Folding::PARAMETERS[:multibranch]
          parameters[:closing] + (2 * parameters[:branch])
        end

        # q1: the structures of a segment that hold exactly one branch.
        def fill_single(tables, span)
          left, right = span
          single = tables[:q1]
          single[span] = single[[left + 1, right]] + single[[left, right - 1]] -
                         single[[left + 1, right - 1]] + tables[:qb][span]
        end

        # q: the segment however it folds, with unpaired bases free, which is
        # what both the exterior loop and a multibranch loop need.
        def fill_exterior(tables, span)
          left, right = span
          exterior = tables[:q]
          total = exterior[[left, right - 1]]
          (left..right).each do |split|
            next if tables[:qb][[split, right]].zero?

            total += exterior[[left, split - 1]] * tables[:qb][[split, right]]
          end
          exterior[span] = total
        end

        # :call-seq:
        #   Tables.probabilities(rna, table, tables) -> hash
        #
        # The probability of each base pair, from the outside pass: a pair's
        # weight inside, times the weight of everything that can surround it,
        # over the partition function.
        def probabilities(rna, table, tables)
          size = rna.length
          total = tables[:q][[0, size - 1]]
          return {} if total <= 0.0

          probabilities = {}
          ordered(tables[:qb]).each do |span|
            weight = exterior_share(tables, span, size) +
                     enclosed_share(rna, table, tables, probabilities, span)
            value = tables[:qb][span] * weight
            probabilities[span] = value if value > 1e-12
          end
          probabilities
        end

        # The pairs with weight, longest span first, which is the order the
        # outside pass needs: a pair is reached through the pairs around it.
        def ordered(paired)
          paired.reject { |_, weight| weight.zero? }.keys.sort_by { |(left, right)| left - right }
        end

        # The share of a pair's probability that comes from it sitting in the
        # exterior loop, with nothing around it.
        def exterior_share(tables, span, size)
          left, right = span
          exterior = tables[:q]
          (exterior[[0, left - 1]] * exterior[[right + 1, size - 1]]) /
            exterior[[0, size - 1]]
        end

        # The share that comes from another pair enclosing this one, either
        # across a loop or as one branch of a multibranch loop.
        def enclosed_share(rna, table, tables, probabilities, span)
          left, right = span
          total = 0.0
          probabilities.each do |outer, probability|
            next unless outer[0] < left && outer[1] > right

            total += (probability / tables[:qb][outer]) *
                     enclosing_weight(rna, table, tables, outer, span)
          end
          total
        end

        # The weight of everything the outer pair can hold around the inner one:
        # the loop between them when the loop model reaches that far, and the
        # arrangements of other branches beside it.
        def enclosing_weight(rna, table, tables, outer, inner)
          before = tables[:q][[outer[0] + 1, inner[0] - 1]]
          after = tables[:q][[inner[1] + 1, outer[1] - 1]]
          arrangements = before * after
          unpaired = (inner[0] - outer[0] - 1) + (outer[1] - inner[1] - 1)
          return arrangements * Ensemble.boltzmann(multibranch_cost) if
            unpaired > Folding::MAX_INTERNAL

          Ensemble.boltzmann(branch_cost(rna, table, outer, inner)) +
            (Ensemble.boltzmann(multibranch_cost) * [arrangements - 1.0, 0.0].max)
        end
      end
    end
  end
end
