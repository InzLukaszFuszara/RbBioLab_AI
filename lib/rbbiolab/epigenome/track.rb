# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require_relative "../errors"
require_relative "../evidence"
require_relative "cell_type"

module RbBioLab
  module Epigenome
    # One interval of a track: a stretch of the genome and what was measured
    # over it.
    #
    # Coordinates are held the way the file format gives them — BED and its
    # relatives are 0-based and half-open — and converted to the 1-based
    # inclusive form only where a report or a window prints them, which is the
    # convention the rest of the application already follows.
    Interval = Struct.new(:chromosome, :start, :stop, :name, :value, :strand,
                          keyword_init: true) do
      # Length of the interval in bases.
      def length = stop - start

      # True when this interval and +other+ share at least one base.
      def overlaps?(chromosome, start, stop)
        self.chromosome == chromosome && self.start < stop && start < self.stop
      end

      # True when +position+, 0-based, falls inside the interval.
      def covers?(chromosome, position)
        self.chromosome == chromosome && position >= start && position < stop
      end

      # The interval as a person reads it: 1-based and inclusive.
      def locus = "#{chromosome}:#{start + 1}-#{stop}"

      # The interval as data, for +--json+ and for a table.
      def to_h
        { chromosome: chromosome, start: start, stop: stop, name: name,
          value: value, strand: strand }.compact
      end
    end

    # A set of intervals measured in one biosample by one assay.
    #
    # A track is never anonymous. It carries the biosample it was measured in,
    # the assay that produced it, the source it was fetched from and its
    # evidence level, and every answer read off it repeats them. That is what
    # makes the cell-type axis enforceable: a query names a cell type, and
    # CellType.agree! refuses a track measured in another one.
    #
    #   track = RbBioLab::Epigenome::Track.read_bed("atac.bed",
    #                                               cell_type: :hspc, assay: :atac)
    #   track.overlapping("chr11", 5_227_000, 5_228_000).length
    #
    class Track
      # [CellType] the biosample the track was measured in.
      attr_reader :cell_type
      # [Symbol] the assay, e.g. +:atac+ or +:h3k27ac+.
      attr_reader :assay
      # [Array<Interval>] the intervals, in file order.
      attr_reader :intervals
      # [String, nil] the dataset or accession the track came from.
      attr_reader :source
      # [Evidence::Level] how well founded the track's claims are.
      attr_reader :evidence
      # [String, nil] the file the track was read from.
      attr_reader :path

      # :call-seq:
      #   Track.new(cell_type:, assay:, intervals:, source: nil,
      #             evidence: :published_once, path: nil) -> track
      #
      # Builds a track. +cell_type+ is required and refused when missing, which
      # is the rule the whole module rests on.
      def initialize(cell_type:, assay:, intervals:, source: nil,
                     evidence: :published_once, path: nil)
        @cell_type = CellType.require!(cell_type)
        @assay = assay.to_sym
        @intervals = intervals.freeze
        @source = source&.freeze
        @evidence = Evidence.level(evidence)
        @path = path&.freeze
      end

      # How many intervals the track holds.
      def count = @intervals.length

      # The chromosomes the track has intervals on.
      def chromosomes = @intervals.map(&:chromosome).uniq

      # :call-seq:
      #   overlapping(chromosome, start, stop) -> array of interval
      #
      # Every interval sharing a base with the region, 0-based half-open.
      def overlapping(chromosome, start, stop)
        @intervals.select { |interval| interval.overlaps?(chromosome, start, stop) }
      end

      # :call-seq:
      #   at(chromosome, position) -> array of interval
      #
      # Every interval covering one 0-based position.
      def at(chromosome, position)
        @intervals.select { |interval| interval.covers?(chromosome, position) }
      end

      # The share of a region the track's intervals cover, 0.0 to 1.0. It is
      # computed from merged intervals, so overlapping peaks cannot push the
      # coverage above 1.
      def covered_fraction(chromosome, start, stop)
        span = stop - start
        raise Error, "an empty region has no coverage" unless span.positive?

        merged = merge(overlapping(chromosome, start, stop))
        bases = merged.sum { |interval| [interval.stop, stop].min - [interval.start, start].max }
        bases.fdiv(span)
      end

      # :call-seq:
      #   claim(statement, note: nil) -> Evidence::Claim
      #
      # A claim read off this track, carrying the track's biosample, source and
      # evidence level, so the caller cannot forget to attach them.
      def claim(statement, note: nil)
        Evidence::Claim.new(statement: statement, level: @evidence, source: @source,
                            biosample: @cell_type.label, note: note)
      end

      # The one line that says where the track came from.
      def provenance
        [@assay, "in", @cell_type.provenance, @source && "from #{@source}"].compact.join(" ")
      end

      # The track as data, without its intervals.
      def to_h
        { assay: @assay, cell_type: @cell_type.name, intervals: count,
          source: @source, evidence: @evidence.name, path: @path }.compact
      end

      # Intervals merged where they overlap or touch, in genome order.
      def merge(intervals = @intervals)
        intervals.sort_by { |interval| [interval.chromosome, interval.start] }
                 .each_with_object([]) do |interval, merged|
          last = merged.last
          if last && last.chromosome == interval.chromosome && interval.start <= last.stop
            merged[-1] = Interval.new(chromosome: last.chromosome, start: last.start,
                                      stop: [last.stop, interval.stop].max)
          else
            merged << interval
          end
        end
      end

      # Readers for the text formats the public portals serve. Nothing binary
      # is read here: bigWig and bigBed are indexed binary containers, and the
      # portals offer a BED or bedGraph form of the same data, which is what a
      # user can also inspect for themselves.
      class << self
        # :call-seq:
        #   Track.read_bed(path, cell_type:, assay:, **rest) -> track
        #
        # Reads BED3 to BED6: chromosome, start, stop, and where present name,
        # score and strand.
        def read_bed(path, cell_type:, assay:, **rest)
          intervals = each_row(path, 3) do |fields|
            Interval.new(chromosome: fields[0], start: Integer(fields[1]), stop: Integer(fields[2]),
                         name: fields[3], value: (Float(fields[4], exception: false) if fields[4]),
                         strand: strand_of(fields[5]))
          end
          new(cell_type: cell_type, assay: assay, intervals: intervals, path: path, **rest)
        end

        # :call-seq:
        #   Track.read_bed_graph(path, cell_type:, assay:, **rest) -> track
        #
        # Reads bedGraph: chromosome, start, stop and one value per interval,
        # which is the form a signal or a methylation percentage arrives in.
        def read_bed_graph(path, cell_type:, assay:, **rest)
          intervals = each_row(path, 4) do |fields|
            Interval.new(chromosome: fields[0], start: Integer(fields[1]),
                         stop: Integer(fields[2]), value: Float(fields[3]))
          end
          new(cell_type: cell_type, assay: assay, intervals: intervals, path: path, **rest)
        end

        # :call-seq:
        #   Track.read_narrow_peak(path, cell_type:, assay:, **rest) -> track
        #
        # Reads ENCODE narrowPeak. The signal value of column 7 becomes the
        # interval's value and the summit offset of column 10 its name, so the
        # distance from a cut site to the summit stays available.
        def read_narrow_peak(path, cell_type:, assay:, **rest)
          intervals = each_row(path, 10) do |fields|
            Interval.new(chromosome: fields[0], start: Integer(fields[1]),
                         stop: Integer(fields[2]), name: "summit+#{fields[9]}",
                         value: Float(fields[6]), strand: strand_of(fields[5]))
          end
          new(cell_type: cell_type, assay: assay, intervals: intervals, path: path, **rest)
        end

        private

        # Yields the fields of every data row of +path+, skipping comments,
        # browser and track lines, and refusing a row with too few columns.
        def each_row(path, columns)
          raise Errno::ENOENT, path unless File.exist?(path)

          File.readlines(path, chomp: true).filter_map.with_index(1) do |line, number|
            next if line.strip.empty? || line.start_with?("#", "track", "browser")

            fields = line.split(/\t|\s{1,}/)
            if fields.length < columns
              raise FormatError, "#{path}:#{number}: expected #{columns} columns, got #{fields.length}"
            end

            yield fields
          end
        end

        # A strand field read as +:+, +-+ or nil for the BED placeholder.
        def strand_of(field)
          return nil if field.nil? || field == "." || field.empty?

          field
        end
      end
    end
  end
end
