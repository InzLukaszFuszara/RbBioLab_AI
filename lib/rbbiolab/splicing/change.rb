# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require_relative "sites"

module RbBioLab
  module Splicing
    # An allele beside its reference, in splice sites gained and lost.
    #
    #   report = RbBioLab::Splicing::Change.between(reference, allele)
    #   report.gained.first.sentence
    #
    # Matches are compared by the bases around them rather than by position, so
    # an allele that is shorter or longer than its reference can be compared
    # too: a site that moved because an insertion pushed it along is the same
    # site, and is reported as unchanged.
    #
    # A gained donor is the mechanism of several diseases, and of one of the
    # projects this version is checked against: a change deep inside an intron
    # that no protein-coding analysis would flag puts a new exon into the
    # transcript. The report says what the consensus now reads, and stops
    # there: how much of the transcript takes the new site is a measurement.
    class Change
      # What a reader is owed with every comparison of this kind.
      STANDING_NOTES = [
        "A site gained is a site the consensus now matches. Whether the spliceosome uses it, " \
        "and in what share of transcripts, is read from RNA from the edited cells.",
        "A site lost is not a splice event prevented: the spliceosome may use a nearby site " \
        "instead, which is how exon skipping and intron retention both arise.",
        "Only the sequences given are compared. A change outside them, in a branch point or " \
        "in a splicing enhancer, moves splicing too and is invisible here."
      ].freeze

      # Everything one comparison found.
      class Report
        # [Array<Sites::Site>] sites the allele has and the reference does not.
        attr_reader :gained
        # [Array<Sites::Site>] sites the reference has and the allele does not.
        attr_reader :lost
        # [Integer] how many sites both hold.
        attr_reader :kept
        # [Array<String>] what this comparison does not settle.
        attr_reader :notes

        # :call-seq:
        #   Report.new(gained:, lost:, kept:, notes:) -> report
        #
        # Holds one comparison. Change.between makes these.
        def initialize(gained:, lost:, kept:, notes:)
          @gained = gained
          @lost = lost
          @kept = kept
          @notes = notes
        end

        # True when the two alleles match the consensus in the same places.
        def same? = gained.empty? && lost.empty?

        # [String] a title a window can print.
        def summary
          return "no splice-site consensus match differs between the two alleles" if same?

          "#{gained.length} gained, #{lost.length} lost, #{kept} unchanged"
        end
      end

      class << self
        # :call-seq:
        #   Change.between(reference, allele, strands: %i[plus minus], minimum: nil) -> Report
        #
        # What the allele's splice-site consensus matches do that the
        # reference's do not.
        def between(reference, allele, strands: %i[plus minus], minimum: nil)
          before = Sites.scan(reference, strands: strands, minimum: minimum)
          after = Sites.scan(allele, strands: strands, minimum: minimum)
          old = index(before.sites)
          fresh = index(after.sites)
          Report.new(gained: after.sites.reject { |site| old.key?(key(site)) },
                     lost: before.sites.reject { |site| fresh.key?(key(site)) },
                     kept: (old.keys & fresh.keys).length, notes: STANDING_NOTES)
        end

        # :call-seq:
        #   Change.at(reference, allele, position, kind: :donor, strand: :plus) -> Hash
        #
        # The same position in both alleles, whether or not either passes the
        # scan's threshold. This is the question a published variant asks: not
        # what the locus holds, but what this one position now reads.
        def at(reference, allele, position, kind: :donor, strand: :plus)
          { reference: Sites.at(reference, position, kind: kind, strand: strand),
            allele: Sites.at(allele, position, kind: kind, strand: strand) }
        end

        private

        # Sites keyed by what they read, so a shift in position is not a change.
        def index(sites) = sites.to_h { |site| [key(site), site] }

        # What makes two matches the same match.
        def key(site) = [site.kind, site.strand, site.bases, site.matched]
      end
    end
  end
end
