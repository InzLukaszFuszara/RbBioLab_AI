# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require_relative "../errors"
require_relative "../sequence"

module RbBioLab
  module Splicing
    # The splice-site consensus, scanned over a locus.
    #
    #   report = RbBioLab::Splicing::Sites.scan(locus)
    #   report.donors.first.agreement   # => "7 of 9"
    #
    # The scan is the consensus of the U2 spliceosome's two ends: an exon's
    # last three bases and the first six of the intron for a donor, a
    # polypyrimidine tract and the intron's last three bases for an acceptor.
    # Each match is reported with how many consensus positions it keeps, and
    # with whether the invariant dinucleotide is there, because a GT or an AG
    # without the rest of the consensus is common by chance.
    class Sites
      # The 5' donor consensus, exon side first: C/A, A, G, then G, T, A/G, A,
      # G, T. The vertical bar in the literature's "CAG|GTAAGT" falls after the
      # third position.
      DONOR = %w[CA A G G T AG A G T].freeze

      # Where the intron starts inside a donor match.
      DONOR_CUT = 3

      # The 3' acceptor consensus, intron side: a pyrimidine tract, any base,
      # then C, A, G, and the exon's first base, usually G.
      ACCEPTOR = ((["CT"] * 10) + %w[ACGT C A G G]).freeze

      # Where the exon starts inside an acceptor match.
      ACCEPTOR_CUT = 14

      # What a reader is owed with every scan of this kind.
      STANDING_NOTES = [
        "A consensus match is a place to look, not a splice site. This is a motif scan over " \
        "the sequence given, not a splice-site predictor, and a locus of a few kilobases " \
        "matches many times by chance.",
        "The invariant dinucleotide decides nothing on its own: GT at the start of an intron " \
        "is necessary and nowhere near sufficient, and the genome is full of unused ones.",
        "Which of these the spliceosome uses in a given cell is read from RNA, not from DNA."
      ].freeze

      # One match of one consensus.
      Site = Struct.new(:kind, :position, :strand, :bases, :matched, :total, :canonical,
                        keyword_init: true) do
        # [String] how much of the consensus this match keeps.
        def agreement = "#{matched} of #{total}"

        # [String] a line a window can print.
        def sentence
          "#{kind} on the #{strand} strand at #{position}: #{bases}, #{agreement} consensus " \
            "positions, invariant dinucleotide #{canonical ? "present" : "absent"}"
        end

        # Hash form for reports, the CLI and the GUI.
        def to_h
          { kind: kind, position: position, strand: strand, bases: bases, matched: matched,
            total: total, canonical: canonical }
        end
      end

      # Everything one scan found.
      class Report
        # [Array<Site>] donor matches, best agreement first.
        attr_reader :donors
        # [Array<Site>] acceptor matches, best agreement first.
        attr_reader :acceptors
        # [Array<String>] what this scan does not settle.
        attr_reader :notes

        # :call-seq:
        #   Report.new(donors:, acceptors:, notes:) -> report
        #
        # Holds what one scan found. Sites.scan makes these.
        def initialize(donors:, acceptors:, notes:)
          @donors = donors
          @acceptors = acceptors
          @notes = notes
        end

        # [Array<Site>] every match, donors first.
        def sites = donors + acceptors

        # [String] a title a window can print.
        def summary
          "#{donors.length} donor and #{acceptors.length} acceptor consensus " \
            "match#{"es" unless donors.length + acceptors.length == 1}"
        end
      end

      class << self
        # :call-seq:
        #   Sites.scan(sequence, strands: %i[plus minus], minimum: nil) -> Report
        #
        # Every donor and acceptor consensus match in +sequence+. +minimum+ is
        # the least number of consensus positions a match must keep to be
        # reported; left out, only matches carrying the invariant dinucleotide
        # and most of the consensus are listed, because everything else is
        # noise at this length.
        def scan(sequence, strands: %i[plus minus], minimum: nil)
          text = sequence.to_s.upcase
          raise SequenceError, "the sequence is empty" if text.empty?

          donors = []
          acceptors = []
          Array(strands).each do |strand|
            reading = strand.to_sym == :plus ? text : text.reverse.tr("ACGT", "TGCA")
            where = { strand: strand.to_sym, length: text.length }
            donors.concat(matches(reading, DONOR, minimum, kind: :donor, **where))
            acceptors.concat(matches(reading, ACCEPTOR, minimum, kind: :acceptor, **where))
          end
          Report.new(donors: rank(donors), acceptors: rank(acceptors), notes: STANDING_NOTES)
        end

        # :call-seq:
        #   Sites.at(sequence, position, kind: :donor, strand: :plus) -> Site or nil
        #
        # The match of one consensus at one position, whether or not it would
        # pass the scan's threshold. This is how an allele is compared with its
        # reference: the question there is what one position reads, not what
        # the locus holds.
        def at(sequence, position, kind: :donor, strand: :plus)
          text = sequence.to_s.upcase
          reading = strand.to_sym == :plus ? text : text.reverse.tr("ACGT", "TGCA")
          index = strand.to_sym == :plus ? position : text.length - position - 1
          consensus = kind.to_sym == :donor ? DONOR : ACCEPTOR
          cut = kind.to_sym == :donor ? DONOR_CUT : ACCEPTOR_CUT
          start = index - cut
          return nil if start.negative? || start + consensus.length > reading.length

          build(reading, start, consensus, kind: kind.to_sym, strand: strand.to_sym, length: text.length)
        end

        private

        # Every window of the reading strand that keeps enough of the consensus.
        def matches(reading, consensus, minimum, kind:, strand:, length:)
          floor = minimum || (consensus.length - (kind == :donor ? 2 : 3))
          (0..(reading.length - consensus.length)).filter_map do |start|
            site = build(reading, start, consensus, kind: kind, strand: strand, length: length)
            next unless site.canonical && site.matched >= floor

            site
          end
        end

        # One window, scored against the consensus.
        def build(reading, start, consensus, kind:, strand:, length:)
          bases = reading[start, consensus.length]
          matched = consensus.each_with_index.count { |allowed, i| allowed.include?(bases[i]) }
          cut = kind == :donor ? DONOR_CUT : ACCEPTOR_CUT
          pair = kind == :donor ? bases[cut, 2] : bases[cut - 2, 2]
          index = start + cut
          Site.new(kind: kind, position: strand == :plus ? index : length - index - 1,
                   strand: strand, bases: bases, matched: matched, total: consensus.length,
                   canonical: pair == (kind == :donor ? "GT" : "AG"))
        end

        # Best agreement first, then in the order they sit in the sequence.
        def rank(sites) = sites.sort_by { |site| [-site.matched, site.position] }
      end
    end
  end
end
