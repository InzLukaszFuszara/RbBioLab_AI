# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require_relative "view"
require_relative "../render/figure"

module RbBioLab
  module Browser
    # Contacts: a matrix with its boundaries, an arc diagram of the loops, and
    # the genes an intervention at the target could plausibly reach.
    #
    #   view = RbBioLab::Browser::Contacts.view(
    #     matrix: [[1.0, 0.4], [0.4, 1.0]], bins: [5_220_000, 5_240_000], bin_size: 20_000,
    #     boundaries: [5_240_000], loops: [[5_225_000, 5_260_000]],
    #     genes: [{ name: "HBB", start: 5_225_464, stop: 5_229_395 }], target: 5_226_000
    #   )
    #
    # A contact matrix is a population average: it says which pairs of bins were
    # found together often across millions of cells, not that one cell held both
    # contacts at once. The view says so rather than leaving it to be known.
    module Contacts
      # A contact at or above this fraction of the matrix's own maximum is
      # drawn as a strong contact. This application's own line, said wherever
      # it is used.
      STRONG = 0.6

      # Said on every matrix.
      A_MATRIX_IS_A_POPULATION =
        "A contact matrix is an average over millions of cells. A pair of bins " \
        "contacting often does not mean one cell held that contact, and two strong " \
        "contacts in the matrix need not have existed in the same cell."

      # Said wherever a boundary is drawn.
      A_BOUNDARY_IS_A_CALL =
        "A domain boundary is a call made by an algorithm at a resolution. It moves " \
        "when the bin size moves, and a gene just outside one is not out of reach."

      # Said with the reach panel.
      REACH_IS_NOT_REGULATION =
        "A gene inside the same domain as the target is a gene an intervention could " \
        "plausibly reach. Whether it is regulated by the element is a measurement, " \
        "and the reach panel is where to start looking rather than the answer."

      # Said wherever an arc is drawn.
      AN_ARC_IS_A_FREQUENCY =
        "An arc is a contact frequency between two positions, drawn as a curve for " \
        "legibility. The curve is not a path anything travels along."

      module_function

      # :call-seq:
      #   view(matrix:, bins:, bin_size:, boundaries: [], loops: [], genes: [],
      #        target: nil, width: 880) -> Browser::View
      #
      # The matrix with its boundaries above it, the loops as arcs beneath, and
      # the genes within reach of +target+ listed in the table.
      def view(matrix:, bins:, bin_size:, boundaries: [], loops: [], genes: [], target: nil,
               width: 880)
        grid = Array(matrix).map { |row| Array(row).map(&:to_f) }
        raise ArgumentError, "a contact view needs a matrix" if grid.empty?
        raise ArgumentError, "a bin start is needed per matrix row" if Array(bins).length != grid.length

        found = target.nil? ? [] : reach(genes: genes, boundaries: boundaries, target: target)
        View.new(title: title(grid, found, target),
                 columns: %w[GENE SPAN WITHIN BASIS],
                 rows: table(found, target, boundaries),
                 notes: notes(grid, boundaries, loops, target),
                 figure: frame(grid, bins: bins, bin_size: bin_size,
                                     boundaries: boundaries, loops: loops, width: width))
      end

      # :call-seq:
      #   domain(boundaries:, position:) -> Array
      #
      # The half-open interval between the boundaries either side of
      # +position+, as <tt>[start, stop]</tt>, with +nil+ for an open end. A
      # position with no boundary either side is in one open domain, which is
      # what an unbounded region honestly is.
      def domain(boundaries:, position:)
        sorted = Array(boundaries).map(&:to_i).sort
        [sorted.select { |edge| edge <= position }.max, sorted.find { |edge| edge > position }]
      end

      # :call-seq:
      #   reach(genes:, boundaries:, target:) -> Array<Hash>
      #
      # The genes whose span overlaps the target's own domain. A gene is
      # included where any part of it is inside, because a promoter at the edge
      # of a domain is inside it.
      def reach(genes:, boundaries:, target:)
        start, stop = domain(boundaries: boundaries, position: target.to_i)
        Array(genes).select do |gene|
          (start.nil? || gene[:stop].to_i >= start) && (stop.nil? || gene[:start].to_i <= stop)
        end
      end

      # :call-seq:
      #   strong(matrix) -> Integer
      #
      # How many off-diagonal cells are at or above STRONG of the matrix's own
      # maximum. The diagonal is left out: a bin contacts itself by definition.
      def strong(matrix)
        peak = matrix.flatten.max.to_f
        return 0 if peak <= 0

        matrix.each_with_index.sum do |row, r|
          row.each_with_index.count { |value, c| r != c && (value / peak) >= STRONG }
        end
      end

      # The heading: the matrix's size, and what is in reach where a target was
      # given.
      def title(grid, found, target)
        size = "#{grid.length}x#{grid.length} bins, #{strong(grid)} strong off-diagonal contact(s)"
        return size if target.nil?

        "#{size}; #{found.length} gene(s) within reach of #{target}"
      end

      # One row per gene in reach, saying which domain put it there.
      def table(found, target, boundaries)
        return [["none", "\u2014", "\u2014", "no target position was given"]] if target.nil?

        start, stop = domain(boundaries: boundaries, position: target.to_i)
        within = "#{start || "open"}-#{stop || "open"}"
        found.map do |gene|
          [gene[:name].to_s, "#{gene[:start]}-#{gene[:stop]}", within,
           "its span overlaps the target's domain at this bin size"]
        end
      end

      # The sentences that travel with the frame.
      def notes(grid, boundaries, loops, target)
        sentences = [A_MATRIX_IS_A_POPULATION]
        sentences << A_BOUNDARY_IS_A_CALL if Array(boundaries).any?
        sentences << AN_ARC_IS_A_FREQUENCY if Array(loops).any?
        sentences << REACH_IS_NOT_REGULATION unless target.nil?
        if strong(grid).zero?
          sentences << "No off-diagonal contact reaches this view's own strong line. " \
                       "That is this matrix's depth as much as its structure."
        end
        sentences
      end

      # The frame: the matrix as cells, the boundaries as columns over it, the
      # loops as arcs beneath it.
      def frame(grid, bins:, bin_size:, boundaries:, loops:, width:)
        cell = [((width - 40) / grid.length) - 1, 24].min
        cell = [cell, 2].max
        side = grid.length * (cell + 1)
        figure = Render::Figure.new(width: width, height: side + 130)
        peak = grid.flatten.max.to_f
        shades = grid.map { |row| row.map { |v| Render::Figure.shade(peak.positive? ? v / peak : 0) } }
        figure.cells(shades, origin: [20, 20], cell: cell)
        draw_boundaries(figure, boundaries, bins: bins, bin_size: bin_size, cell: cell,
                                            side: side)
        draw_loops(figure, loops, bins: bins, bin_size: bin_size, cell: cell, side: side)
        figure
      end

      # Each boundary as a vertical rule through the matrix.
      def draw_boundaries(figure, boundaries, bins:, bin_size:, cell:, side:)
        Array(boundaries).each do |edge|
          x = 20 + (column_of(edge, bins, bin_size) * (cell + 1))
          figure.column(x, from: 20, to: 20 + side)
        end
      end

      # Each loop as an arc beneath the matrix, between its two ends.
      def draw_loops(figure, loops, bins:, bin_size:, cell:, side:)
        baseline = side + 100
        figure.rule(baseline, from: 20, to: figure.width - 20)
        Array(loops).each do |first, second|
          x0 = 20 + (column_of(first, bins, bin_size) * (cell + 1))
          x1 = 20 + (column_of(second, bins, bin_size) * (cell + 1))
          figure.link(x0, x1, Render::Figure::LINK, baseline: baseline, height: 70)
        end
      end

      # Which matrix column a coordinate falls in, clamped to the matrix, so a
      # loop with one end outside the view is drawn at the edge rather than
      # dropped silently.
      def column_of(coordinate, bins, bin_size)
        first = Array(bins).first.to_i
        index = ((coordinate.to_i - first) / [bin_size.to_i, 1].max)
        index.clamp(0, Array(bins).length - 1)
      end

      private_class_method :title, :table, :notes, :frame, :draw_boundaries, :draw_loops,
                           :column_of
    end
  end
end
