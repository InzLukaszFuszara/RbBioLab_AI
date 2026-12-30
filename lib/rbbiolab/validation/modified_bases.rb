# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

module RbBioLab
  module Validation
    # The modified bases a basecaller wrote into the reads themselves, read
    # straight from the alignment.
    #
    # A long-read basecaller records what it thought of each base in the +MM+
    # and +ML+ tags of the SAM/BAM record: which bases of one kind carry a
    # modification, which modification, and how sure it was. Those tags are
    # part of the open SAMtags specification, so this reader is RbBioLab AI's
    # own. The program usually used for them, modkit, is under the Oxford
    # Nanopore Technologies Public License, which allows research use only and
    # forbids combining the covered software with a GPL, LGPL or AGPL work — so
    # this project may not use it at all, not merely not ship it.
    #
    # What this module holds to:
    #
    # * **A probability is not a call.** Between the thresholds the base is
    #   reported as no call, because a basecaller that is unsure is a
    #   measurement about the basecaller.
    # * **An unlisted base is only unmodified when the tag says so.** The
    #   specification's +?+ flag means the caller gave no opinion on the bases
    #   it left out, and those stay no call.
    # * **A read that was hard-clipped is refused**: the skip counts are over
    #   the bases the basecaller saw, and some of them are gone.
    module ModifiedBases
      # Above this probability the base is called modified, below one minus it
      # unmodified, and in between neither.
      THRESHOLD = 0.8

      # The modification codes the specification names, with what they mean.
      CODES = { "m" => "5-methylcytosine", "h" => "5-hydroxymethylcytosine",
                "f" => "5-formylcytosine", "c" => "5-carboxylcytosine",
                "a" => "6-methyladenine", "g" => "7-methylguanine",
                "o" => "8-oxoguanine", "e" => "4-methylcytosine",
                "b" => "5-hydroxymethyluracil", "n" => "pseudouridine" }.freeze

      # What this reader does not settle.
      LIMITS = ["A call here is the basecaller's, read back without being " \
                "recalculated: the model that wrote the tag decides what the " \
                "probability means.",
                "A base between the two thresholds is no call. It is not reported as " \
                "unmodified, because an unsure caller is a fact about the caller.",
                "A base the tag never mentions is unmodified only where the tag says " \
                "so. Under the specification's ? flag the caller gave no opinion and " \
                "the base stays uncalled.",
                "These are the reads that aligned here. Whether they are enough of " \
                "the population to describe it is a coverage question, which " \
                "Validation::Mosaic answers."].freeze

      # One base, on one read, with what the caller thought of it.
      Call = Struct.new(:read, :reference, :position, :code, :probability, :call, :strand,
                        keyword_init: true) do
        # What the modification is called, where the specification names it.
        def modification = CODES.fetch(code.to_s, "modification #{code}")

        # True when the caller was sure enough either way.
        def called? = call != :no_call
      end

      # Every call of one file.
      Report = Struct.new(:calls, :reads, :skipped, :threshold, :limits, :notes,
                          keyword_init: true) do
        # The reference positions that carry at least one call, in order.
        def positions = calls.map(&:position).uniq.sort

        # The calls of one read, position by position.
        def by_read = calls.group_by(&:read)

        # How many calls came out either way.
        def counted(kind) = calls.count { |call| call.call == kind }
      end

      module_function

      # :call-seq:
      #   ModifiedBases.read(path, threshold: THRESHOLD) -> report
      #
      # Every modified-base call of a SAM file, projected onto the reference.
      # Unmapped and secondary alignments are left out and counted.
      def read(path, threshold: THRESHOLD)
        records = RbBioLab::IO::Sam.records(path)
        wanted, skipped = records.partition { |record| usable?(record) }
        calls = wanted.flat_map { |record| calls_for(record, threshold) }
        Report.new(calls: calls, reads: wanted.length, skipped: skipped.length,
                   threshold: threshold, limits: LIMITS,
                   notes: notes_for(calls, wanted, skipped)).freeze
      end

      # Whether a record is one this reader should read at all.
      def usable?(record) = !record.unmapped? && !record.secondary?

      # :call-seq:
      #   ModifiedBases.calls_for(record, threshold = THRESHOLD) -> array
      #
      # The calls of one alignment record, from its +MM+ and +ML+ tags.
      def calls_for(record, threshold = THRESHOLD)
        tag = record.tag("MM") || record.tag("Mm")
        return [] if tag.nil? || tag.empty?

        if record.hard_clipped?
          raise Error, "read #{record.name} is hard-clipped, so the bases the " \
                       "modification counts are over are not all here"
        end

        likelihoods = record.tag("ML") || record.tag("Ml") || []
        positions = reference_positions(record)
        walk(record, tag, likelihoods, positions, threshold)
      end

      # Each entry of the MM tag in turn, taking its share of the ML list.
      def walk(record, tag, likelihoods, positions, threshold)
        taken = 0
        entries(tag).flat_map do |entry|
          offsets = read_offsets(record, entry)
          scores = likelihoods[taken, offsets.length] || []
          taken += offsets.length
          offsets.each_with_index.filter_map do |offset, index|
            call_for(record, entry, positions[offset], scores[index], threshold)
          end
        end
      end

      # :call-seq:
      #   ModifiedBases.entries(tag) -> array
      #
      # The MM tag split into its entries: the base, the strand, the
      # modification code, whether unlisted bases are uncalled, and the skip
      # counts.
      def entries(tag)
        tag.to_s.split(";").reject(&:empty?).map do |entry|
          head, *skips = entry.split(",")
          match = head.match(/\A([ACGTUN])([+-])([a-z]+|\d+)([.?])?\z/) or
            raise Error, "this is not a modification entry: #{head.inspect}"

          { base: match[1], strand: match[2], code: match[3], implicit: match[4] != "?",
            skips: skips.map { |skip| Integer(skip) } }
        end
      end

      # Which bases of the read the entry's skip counts point at, as offsets
      # into the record's own sequence.
      def read_offsets(record, entry)
        bases = oriented(record)
        wanted = bases.each_char.with_index.filter_map do |base, index|
          index if base == entry[:base]
        end
        offsets = []
        cursor = 0
        entry[:skips].each do |skip|
          cursor += skip
          offsets << wanted[cursor]
          cursor += 1
        end
        offsets.compact.map { |offset| record.reverse? ? bases.length - 1 - offset : offset }
      end

      # The read's bases as the basecaller wrote them: a reverse alignment
      # holds them reverse-complemented, and the counts are over the original.
      def oriented(record)
        return record.sequence unless record.reverse?

        record.sequence.reverse.tr("ACGTN", "TGCAN")
      end

      # :call-seq:
      #   ModifiedBases.reference_positions(record) -> array
      #
      # Where each base of the read sits on the reference, 1-based, with nil
      # for a base the reference has nothing to put it against.
      def reference_positions(record)
        positions = []
        reference = record.position
        record.operations.each do |length, operation|
          case operation
          when "M", "=", "X" then length.times do
            positions << reference
            reference += 1
          end
          when "I", "S" then length.times { positions << nil }
          when "D", "N" then reference += length
          end
        end
        positions
      end

      # One base's call, where the alignment put it somewhere.
      def call_for(record, entry, position, score, threshold)
        return nil if position.nil? || score.nil?

        probability = (score + 0.5) / 256.0
        Call.new(read: record.name, reference: record.reference, position: position,
                 code: entry[:code], probability: probability.round(4),
                 call: verdict(probability, threshold, entry),
                 strand: strand_of(record, entry)).freeze
      end

      # Modified, unmodified, or neither.
      def verdict(probability, threshold, _entry)
        return :modified if probability >= threshold
        return :unmodified if probability <= 1.0 - threshold

        :no_call
      end

      # Which strand the modification was called on.
      def strand_of(record, entry)
        same = entry[:strand] == "+"
        forward = record.reverse? ? !same : same
        forward ? :plus : :minus
      end

      # :call-seq:
      #   ModifiedBases.pattern(report, positions = nil) -> hash
      #
      # The reads as the methylation map reads them: one string per read, 1 for
      # a modified base, 0 for an unmodified one and . where there is no call.
      # It answers with the strings and the positions they line up with.
      def pattern(report, positions = nil)
        columns = positions || report.positions
        reads = report.by_read.map do |_, calls|
          found = calls.to_h { |call| [call.position, call.call] }
          columns.map { |position| mark(found[position]) }.join
        end
        { reads: reads, positions: columns }
      end

      # One position of one read, as the map draws it.
      def mark(call)
        case call
        when :modified then "1"
        when :unmodified then "0"
        else "."
        end
      end

      # What the reader should say about what it read.
      def notes_for(calls, wanted, skipped)
        notes = ["#{calls.length} call(s) read from #{wanted.length} alignment(s)."]
        if skipped.any?
          notes << "#{skipped.length} alignment(s) were unmapped or not the read's primary " \
                   "alignment and were left out."
        end
        uncalled = calls.count { |call| call.call == :no_call }
        if uncalled.positive?
          notes << "#{uncalled} base(s) fell between the thresholds and are no call, not " \
                   "unmodified."
        end
        notes << "No read carried a modification tag, so there is nothing to call here." if
          calls.empty? && wanted.any?
        notes
      end
    end
  end
end
