# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

module RbBioLab
  class CLI
    # The splicing commands of v3.6.0: the consensus in a locus, what an allele
    # does to it, and the reading frame when exons are left out.
    module Splicing
      # +splice+: every donor and acceptor consensus match in a locus.
      def command_splice(options)
        report = RbBioLab::Splicing::Sites.scan(sequence_from(options))
        return puts(JSON.pretty_generate(report.sites.map(&:to_h))) if options[:json]

        puts(report.summary)
        report.sites.each { |site| puts("  #{site.sentence}") }
        report.notes.each { |note| puts("  - #{note}") }
      end

      # +cryptic+: the same locus in two alleles, in sites gained and lost.
      def command_cryptic(options)
        allele = options[:allele_sequence] or
          raise Error, "--allele-sequence is the FASTA of the other allele"
        report = RbBioLab::Splicing::Change.between(sequence_from(options),
                                                    IO::Fasta.read(allele).first)
        if options[:json]
          return puts(JSON.pretty_generate({ gained: report.gained.map(&:to_h),
                                             lost: report.lost.map(&:to_h) }))
        end

        puts(report.summary)
        report.gained.each { |site| puts("  gained: #{site.sentence}") }
        report.lost.each { |site| puts("  lost:   #{site.sentence}") }
        report.notes.each { |note| puts("  - #{note}") }
      end

      # +skipping+: what the reading frame does when exons are left out.
      def command_skipping(options)
        lengths = options[:exon_lengths] or
          raise Error, "--exon-lengths is the length of each exon, in order"
        plan = RbBioLab::Splicing::Skipping.plan(lengths, missing: options[:missing_exons] || [],
                                                          skip: options[:skip_exons] || [],
                                                          first: options[:first_exon] || 1)
        return puts(JSON.pretty_generate(plan.exons.map(&:to_h))) if options[:json]

        puts(plan.summary)
        plan.exons.each { |exon| puts("  #{exon.sentence}") }
        plan.junctions.each { |line| puts("  #{line}") }
        plan.notes.each { |note| puts("  - #{note}") }
      end
    end
  end
end
