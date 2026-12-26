# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require_relative "../errors"
require_relative "../assay"

module RbBioLab
  module Assay
    # Global alignment of a read against an amplicon.
    #
    #   pair = RbBioLab::Assay::Alignment.global("ACGTACGT", "ACGACGT")
    #   pair.reference  # => "ACGTACGT"
    #   pair.query      # => "ACG-ACGT"
    #
    # This is Needleman–Wunsch with a linear gap penalty, which is what an
    # amplicon window needs: the reads are short, the reference is one locus,
    # and a linear penalty keeps a single long deletion from being split into
    # several short ones the way a per-base penalty does when it is too harsh.
    # It is not a read aligner for a genome; Assay::Amplicon collapses identical
    # reads before aligning, so a run of a hundred thousand reads is a few
    # thousand alignments.
    module Alignment
      # Score for a matching base.
      MATCH = 2

      # Penalty for a mismatched base.
      MISMATCH = -3

      # Penalty for one base of gap.
      GAP = -4

      # Two aligned strings and what it cost to align them.
      Pair = Struct.new(:reference, :query, :score, keyword_init: true) do
        # How many aligned columns there are.
        def length = reference.length

        # Columns where both strings carry a base and the bases differ.
        def mismatches
          reference.each_char.zip(query.each_char).count do |left, right|
            left != "-" && right != "-" && left != right
          end
        end

        # Bases of the reference missing from the query.
        def deleted = query.count("-")

        # Bases of the query absent from the reference.
        def inserted = reference.count("-")

        # The net change in length the query carries.
        def net = inserted - deleted

        # Whether the query carries any indel at all.
        def indel? = (inserted + deleted).positive?
      end

      module_function

      # :call-seq:
      #   global(reference, query, match: MATCH, mismatch: MISMATCH, gap: GAP) -> pair
      #
      # Aligns +query+ against the whole of +reference+. Both are upper-cased
      # and must be non-empty.
      def global(reference, query, match: MATCH, mismatch: MISMATCH, gap: GAP)
        reference = reference.to_s.upcase
        query = query.to_s.upcase
        raise SequenceError, "cannot align an empty sequence" if reference.empty? || query.empty?

        scores = { match: match, mismatch: mismatch, gap: gap }
        trace(reference, query, score_matrix(reference, query, scores), scores)
      end

      # The scoring matrix, row by row, with the first row and column seeded
      # with the cost of opening at the edge.
      def score_matrix(reference, query, scores)
        match, mismatch, gap = scores.values_at(:match, :mismatch, :gap)
        rows = query.length + 1
        columns = reference.length + 1
        matrix = Array.new(rows) { Array.new(columns, 0) }
        (1...columns).each { |column| matrix[0][column] = column * gap }
        (1...rows).each do |row|
          matrix[row][0] = row * gap
          (1...columns).each do |column|
            same = query[row - 1] == reference[column - 1]
            matrix[row][column] = [matrix[row - 1][column - 1] + (same ? match : mismatch),
                                   matrix[row - 1][column] + gap,
                                   matrix[row][column - 1] + gap].max
          end
        end
        matrix
      end

      # Walks the matrix back from the corner into a pair of aligned strings.
      def trace(reference, query, matrix, scores)
        row = query.length
        column = reference.length
        top = +""
        bottom = +""

        while row.positive? || column.positive?
          step = step_for(reference, query, matrix, [row, column], scores)
          top << (%i[left diagonal].include?(step) ? reference[column - 1] : "-")
          bottom << (%i[up diagonal].include?(step) ? query[row - 1] : "-")
          row -= 1 unless step == :left
          column -= 1 unless step == :up
        end

        Pair.new(reference: top.reverse, query: bottom.reverse, score: matrix[query.length][reference.length])
      end

      # Which cell the score at (row, column) came from.
      def step_for(reference, query, matrix, cell, scores)
        row, column = cell
        match, mismatch, gap = scores.values_at(:match, :mismatch, :gap)
        return :left if row.zero?
        return :up if column.zero?

        same = query[row - 1] == reference[column - 1]
        current = matrix[row][column]
        return :diagonal if current == matrix[row - 1][column - 1] + (same ? match : mismatch)
        return :up if current == matrix[row - 1][column] + gap

        :left
      end
    end
  end
end
