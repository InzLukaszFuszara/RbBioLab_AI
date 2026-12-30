# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require_relative "form"
require_relative "result"

module RbBioLab
  module Gui
    # The windows of the Splicing group, added in v3.6.0: where the splice-site
    # consensus matches in a locus, what an allele does to those matches, and
    # what the reading frame does when exons are left out.
    #
    # What these windows hold to:
    #
    # * **A consensus match is a place to look.** The sites window says how
    #   many consensus positions each match keeps and whether the invariant
    #   dinucleotide is there, and calls none of them a splice site.
    # * **A site gained is not an exon included.** The comparison window
    #   reports what the sequence now reads; which transcripts take the new
    #   site is read from RNA.
    # * **Arithmetic is not an outcome.** The skipping window says whether the
    #   frame reads through and nothing about whether the shortened protein
    #   works.
    # * **No efficiency.** Nothing in this group gives a share of transcripts,
    #   a rate or a dose.
    module SplicingWindows
      # What each command asks for, and whether it can run without it.
      ASKS = {
        splice: { keys: [], required: [] },
        cryptic: { keys: %i[allele_sequence], required: %i[allele_sequence] },
        skipping: { keys: %i[exon_lengths first_exon missing_exons skip_exons],
                    required: %i[exon_lengths] }
      }.freeze

      module_function

      # Whether this module runs a command.
      def runs?(id) = ASKS.key?(id.to_sym)

      # What the window says is running while a command runs.
      def label(id)
        { splice: "Splice-site consensus in this locus",
          cryptic: "What the allele does to the splice sites",
          skipping: "What the reading frame does" }.fetch(id.to_sym, id.to_s.capitalize)
      end

      # A consensus scan of a locus is one pass over a few kilobases.
      def long?(_id, _document) = false

      # The form a command's window shows, prefilled from what is open.
      def form(id, document)
        asks = ASKS.fetch(id.to_sym)
        form = Form.new(id.to_sym, asks[:keys], required: asks[:required])
        asks[:keys].each do |key|
          value = document[key]
          form.set(key, value) unless value.nil?
        end
        form
      end

      # Carries out a command with what the form holds.
      def run(id, document, values, _token = nil)
        send("run_#{id}", document, values)
      rescue SafetyRefusal => e
        Result.refusal("Refused: #{label(id)}", e.reasons)
      end

      # The sequence these commands work on, or the sentence that says how to
      # open one.
      def sequence(document)
        document.sequence ||
          raise(Error, "open the locus first: Home ▸ Open FASTA, or Open GenBank")
      end

      # +splice+: every donor and acceptor consensus match in the open locus.
      def run_splice(document, _values)
        report = RbBioLab::Splicing::Sites.scan(sequence(document))
        rows = report.sites.map do |site|
          [site.kind.to_s, site.position.to_s, site.strand.to_s, site.bases, site.agreement,
           site.canonical ? "yes" : "no"]
        end
        Result.table(report.summary, %w[KIND POSITION STRAND BASES CONSENSUS DINUCLEOTIDE], rows,
                     notes: report.notes)
      end

      # +cryptic+: the same locus in two alleles, in sites gained and lost.
      def run_cryptic(document, values)
        reference = sequence(document)
        allele = allele_sequence(values[:allele_sequence])
        report = RbBioLab::Splicing::Change.between(reference, allele)
        rows = (report.gained.map { |site| ["gained", site] } +
                report.lost.map { |site| ["lost", site] }).map do |state, site|
          [state, site.kind.to_s, site.position.to_s, site.strand.to_s, site.bases,
           site.agreement, site.canonical ? "yes" : "no"]
        end
        Result.table(report.summary,
                     %w[CHANGE KIND POSITION STRAND BASES CONSENSUS DINUCLEOTIDE], rows,
                     notes: report.gained.map(&:sentence) + report.notes)
      end

      # The other allele, read from the file the form names.
      def allele_sequence(path)
        raise Error, "choose the FASTA of the other allele" if path.to_s.empty?

        require "rbbiolab/io/fasta"
        record = RbBioLab::IO::Fasta.read(path.to_s).first
        record or raise Error, "#{path} holds no sequence"
      end

      # +skipping+: what the reading frame does when exons are left out.
      def run_skipping(_document, values)
        plan = RbBioLab::Splicing::Skipping.plan(values[:exon_lengths],
                                                 missing: values[:missing_exons] || [],
                                                 skip: values[:skip_exons] || [],
                                                 first: values[:first_exon] || 1)
        rows = plan.exons.map do |exon|
          [exon.number.to_s, exon.length.to_s, (exon.length % 3).to_s, exon.state.to_s]
        end
        Result.table(plan.summary, %w[EXON BASES SHIFT STATE], rows,
                     notes: plan.junctions + plan.notes)
      end
    end
  end
end
