# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require_relative "../errors"
require_relative "../assay"

module RbBioLab
  module Assay
    # The events an amplicon never sees: large deletions, translocations,
    # chromosome loss and vector integration.
    #
    #   report = RbBioLab::Assay::Structural.detect(alignments, cut_sites: sites)
    #   report.findings.map(&:kind)   # => [:large_deletion, :translocation]
    #
    # These matter because the usual readout hides them. An amplicon of 250
    # bases cannot show a deletion of 5 kb: the allele simply does not amplify,
    # and the reads that remain look like a clean population. So an editing rate
    # measured by amplicon sequencing is an underestimate of how many alleles
    # were changed, and RbBioLab AI says so wherever it reports one.
    module Structural
      # A deletion at least this long will not amplify in a standard amplicon.
      LARGE_DELETION = 300

      # Events found in fewer reads than this are reported as candidates.
      MIN_SUPPORT = 3

      # The kinds of event, with what each one implies.
      KINDS = {
        large_deletion: "A deletion too long for the amplicon to carry, so it is " \
                        "invisible to the usual editing rate and makes it an underestimate.",
        translocation: "Two cut sites joined to each other. Expected whenever two " \
                       "guides cut at once, and the reason a multiplex edit needs a " \
                       "translocation assay rather than an editing rate.",
        inversion: "The segment between two cuts rejoined backwards, which a " \
                   "paired-guide deletion produces alongside the intended product.",
        chromosome_loss: "Reads from one side of the cut only, across the whole " \
                         "chromosome: the chromosome, or its arm, was lost in part of " \
                         "the population.",
        vector_integration: "Donor or vector sequence found at the cut site, which " \
                            "is integration of the template rather than repair from it."
      }.freeze

      # One event.
      Finding = Struct.new(:kind, :chromosome, :start, :stop, :partner, :reads, :fraction,
                           :note, keyword_init: true) do
        # How long the affected span is, where it has one.
        def span = stop && start ? stop - start : nil

        # Whether there is enough evidence to call this rather than flag it.
        def called? = reads >= MIN_SUPPORT

        # The event in the 1-based inclusive form reports use.
        def locus
          return "#{chromosome}:#{start + 1}-#{stop}" if stop

          "#{chromosome}:#{start + 1}"
        end
      end

      # What was found.
      Report = Struct.new(:total, :findings, :notes, :warnings, keyword_init: true) do
        # Findings of one kind.
        def of(kind) = findings.select { |finding| finding.kind == kind.to_sym }

        # The fraction of reads carrying any structural event.
        def fraction = total.zero? ? 0.0 : (findings.sum(&:reads) / total.to_f).round(4)

        # Whether anything found makes an amplicon editing rate an underestimate.
        def hides_alleles? = findings.any? { |f| %i[large_deletion chromosome_loss].include?(f.kind) }
      end

      module_function

      # :call-seq:
      #   detect(alignments, cut_sites:, donor: nil) -> report
      #
      # Reads split alignments, as a BAM-to-table export gives them: one row per
      # read with +chromosome+, +start+, +stop+, +mate_chromosome+, +mate_start+
      # and +sequence+. Groups them into events around the cut sites.
      def detect(alignments, cut_sites:, donor: nil)
        rows = Array(alignments)
        findings = []
        findings.concat(large_deletions(rows, cut_sites))
        findings.concat(rearrangements(rows, cut_sites))
        findings.concat(integrations(rows, donor)) if donor
        findings.concat(losses(rows, cut_sites))
        Report.new(total: rows.length, findings: fractioned(findings, rows.length),
                   notes: notes_for(cut_sites, rows), warnings: warnings_for(findings, rows))
      end

      # Reads whose two halves land far apart on the same chromosome.
      def large_deletions(rows, cut_sites)
        group(rows.select { |row| same_chromosome?(row) && distance(row) >= LARGE_DELETION }) do |row|
          [:large_deletion, row[:chromosome], near(row[:start], cut_sites), row[:mate_start] || row[:stop]]
        end
      end

      # Reads whose halves land on different chromosomes, or backwards.
      def rearrangements(rows, cut_sites)
        translocations = group(rows.reject { |row| same_chromosome?(row) }) do |row|
          [:translocation, row[:chromosome], near(row[:start], cut_sites), nil, row[:mate_chromosome]]
        end
        inversions = group(rows.select { |row| same_chromosome?(row) && inverted?(row) }) do |row|
          [:inversion, row[:chromosome], near(row[:start], cut_sites), row[:mate_start]]
        end
        translocations + inversions
      end

      # Reads carrying donor or vector sequence at the cut.
      def integrations(rows, donor)
        bases = donor.to_s.upcase
        return [] if bases.empty?

        probe = bases[0, [40, bases.length].min]
        group(rows.select { |row| row[:sequence].to_s.upcase.include?(probe) }) do |row|
          [:vector_integration, row[:chromosome], row[:start], nil]
        end
      end

      # Chromosomes where reads cover one side of the cut only.
      def losses(rows, cut_sites)
        cut_sites.filter_map do |site|
          chromosome = site[:chromosome]
          here = rows.select { |row| row[:chromosome] == chromosome }
          next if here.empty?

          left = here.count { |row| row[:start] < site[:position] }
          right = here.length - left
          next if left.zero? || right.zero? || [left, right].min * 10 > here.length

          Finding.new(kind: :chromosome_loss, chromosome: chromosome, start: site[:position],
                      reads: [left, right].max, fraction: 0.0, note: KINDS[:chromosome_loss])
        end
      end

      # Groups rows into findings, one per distinct position pair.
      def group(rows, &block)
        rows.group_by(&block).map do |key, members|
          kind, chromosome, start, stop, partner = key
          Finding.new(kind: kind, chromosome: chromosome, start: start, stop: stop,
                      partner: partner, reads: members.length, fraction: 0.0, note: KINDS[kind])
        end
      end

      # Whether both halves of the read land on the same chromosome. A blank
      # mate column means the read is not split, not that it landed elsewhere:
      # an exported table writes an empty field, and reading that as another
      # chromosome turns every ordinary read into a translocation.
      def same_chromosome?(row)
        mate = row[:mate_chromosome]
        mate.nil? || mate.to_s.empty? || mate == row[:chromosome]
      end

      # How far apart the halves of a read land.
      def distance(row)
        return 0 if row[:mate_start].nil?

        (row[:mate_start] - (row[:stop] || row[:start])).abs
      end

      # Whether the halves of a read point the same way.
      def inverted?(row) = row[:mate_strand] && row[:strand] && row[:mate_strand] != row[:strand]

      # The cut site nearest a position, or the position itself.
      def near(position, cut_sites)
        site = cut_sites.min_by { |entry| (entry[:position] - position).abs }
        return position if site.nil? || (site[:position] - position).abs > LARGE_DELETION

        site[:position]
      end

      # Fills in each finding's share of the reads.
      def fractioned(findings, total)
        findings.each do |finding|
          finding.fraction = total.zero? ? 0.0 : (finding.reads / total.to_f).round(4)
        end
        findings.sort_by { |finding| -finding.reads }
      end

      # What was searched.
      def notes_for(cut_sites, rows)
        ["#{rows.length} alignment(s) examined around #{cut_sites.length} cut site(s).",
         "A deletion of #{LARGE_DELETION} bases or more is counted as large, because a " \
         "standard amplicon does not carry it.",
         "Multiplex editing produces translocations between the cut sites by design; " \
         "their rate is the measurement, not their presence."]
      end

      # What the report does not cover.
      def warnings_for(findings, rows)
        list = []
        if findings.any? { |f| %i[large_deletion chromosome_loss].include?(f.kind) }
          list << "an amplicon editing rate measured on this sample is an underestimate: " \
                  "alleles carrying a large deletion or a lost chromosome do not amplify"
        end
        weak = findings.reject(&:called?)
        if weak.any?
          list << "#{weak.length} event(s) rest on fewer than #{MIN_SUPPORT} reads and are " \
                  "candidates, not findings"
        end
        if rows.empty?
          list << "no alignment spans a cut site, so nothing here rules a structural event " \
                  "out"
        end
        list
      end
    end
  end
end
