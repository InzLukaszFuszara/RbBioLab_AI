# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require_relative "view"
require_relative "../render/figure"

module RbBioLab
  module Browser
    # Amplicon methylation at single-read resolution: one row per read, one
    # column per CpG, so the patterns are visible rather than averaged away.
    #
    #   view = RbBioLab::Browser::MethylationMap.view(
    #     reads: %w[1111 1111 0000 0000], positions: [5_226_100, 5_226_140, 5_226_180, 5_226_220]
    #   )
    #
    # A read is given as one character per CpG: +1+ methylated, +0+
    # unmethylated, +.+ not covered. A position a read did not cover is drawn
    # as background, never as a zero, because an uncovered CpG and an
    # unmethylated one are different findings.
    module MethylationMap
      # The character a covered, methylated CpG is given as.
      METHYLATED = "1"
      # The character a covered, unmethylated CpG is given as.
      UNMETHYLATED = "0"
      # The character a position the read did not cover is given as.
      NO_CALL = "."

      # A read is mostly methylated above this fraction of its covered CpGs,
      # and mostly unmethylated below one minus it. The line is this
      # application's own and is stated wherever it is used.
      MOSTLY = 0.8

      # Why this view exists at all.
      A_MEAN_HIDES_THE_PATTERN =
        "A mean over the reads is one number for a mixture. Half the reads fully " \
        "methylated and half not gives the same mean as every read half methylated, " \
        "and those are different results."

      # Said on every map.
      A_READ_IS_ONE_MOLECULE =
        "Each row is one read, which is one molecule from one cell. It is not a cell's " \
        "state, because a cell has two alleles and the read carries one of them."

      # Said where the reads were not reported as phased.
      WITHOUT_PHASING_NO_ALLELE =
        "These reads were not reported as phased, so a row is a molecule without an " \
        "allele attached. Which allele a pattern belongs to is a phasing result."

      # Said where no covered position carries a call.
      NOTHING_WAS_COVERED =
        "No read covers a CpG in this region. That is a coverage result, not a " \
        "methylation result, and nothing here says the region is unmethylated."

      module_function

      # :call-seq:
      #   view(reads:, positions:, phased: false, width: 960) -> Browser::View
      #
      # The heat map, with one row per read in pattern order so that the
      # subpopulations sit together rather than in the order they were read.
      def view(reads:, positions:, phased: false, width: 960)
        rows = Array(reads).map(&:to_s)
        sites = Array(positions)
        raise ArgumentError, "a map needs at least one CpG position" if sites.empty?

        ordered = order(rows)
        View.new(title: title(ordered, sites), columns: %w[PATTERN READS COVERED CALL],
                 rows: table(ordered, sites), notes: notes(ordered, phased),
                 figure: frame(ordered, sites, width))
      end

      # :call-seq:
      #   order(reads) -> Array<String>
      #
      # The reads sorted by how methylated they are, so that an all-or-nothing
      # mixture separates into two blocks in the picture instead of being
      # scattered through it.
      def order(reads)
        reads.sort_by { |read| [-fraction(read).to_f, read] }
      end

      # :call-seq:
      #   fraction(read) -> Float or nil
      #
      # The fraction of a read's *covered* CpGs that are methylated, or +nil+
      # where the read covers none. The denominator is the covered positions,
      # never the amplicon's positions, or an uncovered read reads as
      # unmethylated.
      def fraction(read)
        covered = read.to_s.count("#{METHYLATED}#{UNMETHYLATED}")
        return nil if covered.zero?

        read.to_s.count(METHYLATED).to_f / covered
      end

      # :call-seq:
      #   call_for(read) -> Symbol
      #
      # What one read is: +:methylated+, +:unmethylated+, +:mixed+ or
      # +:uncovered+. A read with no covered CpG is uncovered, not unmethylated.
      def call_for(read)
        share = fraction(read)
        return :uncovered if share.nil?
        return :methylated if share >= MOSTLY
        return :unmethylated if share <= 1 - MOSTLY

        :mixed
      end

      # :call-seq:
      #   groups(reads) -> Hash
      #
      # How many reads carry each distinct pattern, commonest first. The
      # patterns are the result; the mean is a summary of them.
      def groups(reads)
        Array(reads).tally.sort_by { |pattern, count| [-count, pattern] }.to_h
      end

      # The heading: the patterns, not the mean.
      def title(reads, sites)
        distinct = groups(reads).length
        "#{reads.length} read(s) over #{sites.length} CpG(s), #{distinct} distinct pattern(s)"
      end

      # One row per distinct pattern, with what that pattern is called.
      def table(reads, _sites)
        groups(reads).map do |pattern, count|
          covered = pattern.count("#{METHYLATED}#{UNMETHYLATED}")
          [pattern, count.to_s, covered.to_s, call_for(pattern).to_s]
        end
      end

      # The sentences that travel with the map.
      def notes(reads, phased)
        sentences = [A_MEAN_HIDES_THE_PATTERN, A_READ_IS_ONE_MOLECULE]
        sentences << WITHOUT_PHASING_NO_ALLELE unless phased
        sentences << NOTHING_WAS_COVERED if reads.all? { |read| call_for(read) == :uncovered }
        calls = reads.map { |read| call_for(read) }.uniq
        if calls.include?(:methylated) && calls.include?(:unmethylated)
          sentences << "Both fully methylated and unmethylated reads are present. That is a " \
                       "mixture of molecules, and the mean over it describes no molecule in it."
        end
        sentences
      end

      # The frame: a cell per read and CpG, uncovered positions left as
      # background so they cannot be read as a measurement.
      def frame(reads, sites, width)
        cell = [((width - 20) / [sites.length, 1].max) - 1, 18].min
        cell = [cell, 2].max
        grid = reads.map { |read| sites.each_index.map { |index| cell_colour(read[index]) } }
        height = (reads.length * (cell + 1)) + 20
        Render::Figure.new(width: width, height: [height, 40].max)
                      .cells(grid, origin: [10, 10], cell: cell)
      end

      # The colour of one call.
      def cell_colour(character)
        return Render::Figure::WARM if character == METHYLATED
        return Render::Figure::COOL if character == UNMETHYLATED

        nil
      end

      private_class_method :title, :table, :notes, :frame, :cell_colour
    end
  end
end
