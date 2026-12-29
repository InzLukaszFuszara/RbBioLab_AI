# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require_relative "form"
require_relative "result"

module RbBioLab
  module Gui
    # The windows of the Validation tab: the Sanger import, the cleavage
    # assay, amplicon NGS, measured off-targets, structural variants, the p53
    # response and the functional readout.
    #
    # What these windows must never do is round an answer into a cleaner one
    # than the data supports:
    #
    # * **An editing rate is always shown with the reads behind it.** A
    #   percentage without its denominator is a number a reader will quote.
    # * **A fit is shown with its quality.** TIDE's R² and its upstream
    #   aberrance travel with the decomposition, and a sample whose trace
    #   disagrees upstream of the cut is refused by the domain layer — the
    #   window shows that refusal.
    # * **An unsplit read is an unsplit read.** The structural window says how
    #   many alignments it saw, so a blank mate column cannot pass as a
    #   translocation.
    module ValidationWindows
      # What each command asks for, and whether it can run without it.
      ASKS = {
        tide: { keys: %i[control trace position], required: %i[control trace position] },
        cleavage: { keys: %i[bands enzyme], required: %i[bands] },
        amplicon: { keys: %i[fastq amplicon fasta position donor window],
                    required: %i[fastq position] },
        measured: { keys: %i[assay table spacer], required: %i[assay table] },
        structural: { keys: %i[table position donor], required: %i[table position] },
        p53: { keys: %i[expression viability], required: %i[expression] },
        readout: { keys: %i[edited control_values readout], required: %i[edited control_values] }
      }.freeze

      module_function

      # Whether this module runs a command.
      def runs?(id) = ASKS.key?(id.to_sym)

      # What the window says is running while a command runs.
      def label(id) = id.to_s.tr("_", " ").capitalize

      # A FASTQ of an amplicon can hold a great many reads, so that one window
      # leaves the main loop and can be cancelled. The rest are tables and
      # traces, which are read in a moment.
      def long?(id, _document) = id.to_sym == :amplicon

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

      # :call-seq:
      #   ValidationWindows.run(id, document, values) -> Result
      #
      # Carries out a command with what the form holds. A refusal from the
      # assay layer — a trace that disagrees upstream of the cut, for one — is
      # shown as a refusal.
      def run(id, document, values, token = nil)
        send("run_#{id}", document, values, token)
      rescue SafetyRefusal => e
        Result.refusal("Refused: #{label(id)}", e.reasons)
      end

      # +tide+: the indel spectrum from a pair of Sanger traces, with the fit
      # quality beside it, because a decomposition without one is a guess
      # dressed as a measurement.
      def run_tide(_document, values, _token = nil)
        control = read_trace(values[:control])
        sample = read_trace(values[:trace])
        result = RbBioLab::Assay::Tide.decompose(control: control, sample: sample,
                                                 cut_base: values[:position])
        rows = result.ranked.map { |size, value| [format("%+d", size), percent(value)] }
        Result.table("#{percent(result.efficiency)} edited, " \
                     "#{percent(result.frameshift)} frameshift",
                     %w[INDEL SHARE], rows,
                     notes: ["Fit: R² #{result.fit}, upstream aberrance " \
                             "#{result.upstream_aberrance}"] +
                            result.warnings + result.notes)
      end

      # A trace, from the sequencer's own ABIF file or from the scan table
      # some instruments export instead. Which one it is is decided by the
      # file, not by a setting, because a user who has a table should not have
      # to find out that the window only takes the other kind.
      def read_trace(path)
        return RbBioLab::Assay::Sanger.read(path) unless path.to_s.match?(/\.(csv|tsv|txt)\z/i)

        RbBioLab::Assay::Sanger.parse_table(File.read(path), File.basename(path))
      end

      # +cleavage+: T7E1 or Surveyor from the band intensities of one lane.
      def run_cleavage(_document, values, _token = nil)
        bands = Array(values[:bands])
        raise Error, "give the parent band and at least one cleaved band" if bands.length < 2

        result = RbBioLab::Assay::MismatchCleavage.quantify(
          parent: bands.first, cleaved: bands.drop(1), enzyme: (values[:enzyme] || :t7e1).to_sym
        )
        Result.report("#{result.percent} % indel",
                      ["#{percent(result.cleaved_fraction)} of the lane was cleaved"],
                      notes: result.warnings + result.notes)
      end

      # +amplicon+: the editing rate from a FASTQ, always beside the reads it
      # was counted from. The file can be large, so this one runs off the main
      # loop and can be cancelled.
      def run_amplicon(_document, values, token = nil)
        reads = RbBioLab::IO::Fastq.read(values[:fastq])
        token&.check!
        report = RbBioLab::Assay::Amplicon.analyse(
          reads, amplicon: amplicon_bases(values), cut_site: values[:position],
                 donor: values[:donor],
                 window: values[:window] || RbBioLab::Assay::Amplicon::WINDOW
        )
        token&.check!
        rows = report.ranked.map do |allele|
          [allele.label, allele.count, percent(allele.fraction)]
        end
        Result.table("#{percent(report.efficiency)} edited of #{report.analysed} read(s)",
                     %w[ALLELE READS SHARE], rows, notes: amplicon_notes(report))
      end

      # The amplicon's bases: typed into the window, or the first record of
      # the FASTA the window was given.
      def amplicon_bases(values)
        return values[:amplicon] if values[:amplicon]

        path = values[:fasta] or raise Error, "give the amplicon's bases, or a FASTA holding them"
        RbBioLab::IO::Fasta.read(path).first.to_s
      end

      # What goes under an amplicon table. Every rate carries its denominator.
      def amplicon_notes(report)
        ["#{report.analysed} read(s) analysed, #{report.discarded} discarded",
         "HDR #{percent(report.hdr_fraction)} / NHEJ #{percent(report.nhej_fraction)}",
         "Frameshift #{percent(report.frameshift_fraction)} of the edits"] +
          report.warnings + report.notes
      end

      # +measured+: an off-target assay table read in and ranked. These are
      # someone's measurements, not a prediction, and the window says which
      # assay they came from.
      def run_measured(_document, values, _token = nil)
        import = RbBioLab::Assay::EmpiricalOffTarget.import(values[:assay].to_sym, values[:table],
                                                            guide: values[:spacer])
        rows = import.ranked.map do |site|
          [site.locus, site.sequence, site.evidence.round(4), site.gene]
        end
        Result.table("#{import.off_target_count} site(s) above background",
                     %w[LOCUS SEQUENCE EVIDENCE GENE], rows,
                     notes: ["On target: #{import.on_target&.locus}",
                             "Measured by #{values[:assay]}"] +
                            import.warnings + import.notes)
      end

      # +structural+: large deletions, translocations and the rest, from a
      # table of split alignments. A blank mate column means an unsplit read,
      # not another chromosome.
      def run_structural(_document, values, _token = nil)
        rows = alignment_rows(values[:table])
        raise Error, "that table holds no alignments" if rows.empty?

        report = RbBioLab::Assay::Structural.detect(
          rows, cut_sites: [{ chromosome: rows.first[:chromosome], position: values[:position] }],
                donor: values[:donor]
        )
        found = report.findings.map do |finding|
          [finding.kind, finding.locus, finding.reads, percent(finding.fraction)]
        end
        Result.table("#{percent(report.fraction)} of #{report.total} alignment(s) " \
                     "carry a structural event",
                     %w[EVENT LOCUS READS SHARE], found,
                     notes: report.warnings + report.notes)
      end

      # One row per read, columns matched by name.
      def alignment_rows(path)
        lines = File.readlines(path, chomp: true)
                    .reject { |line| line.empty? || line.start_with?("#") }
        raise Error, "that table holds no alignments" if lines.empty?

        header = lines.first.split(",").map { |name| name.strip.downcase.to_sym }
        lines.drop(1).map do |line|
          row = header.zip(line.split(",", -1).map(&:strip)).to_h
          row.each { |key, value| row[key] = nil if value.nil? || value.empty? }
          %i[start stop mate_start].each { |key| row[key] = row[key]&.to_i }
          row
        end
      end

      # +p53+: whether the pathway answered the cut, and whether the pool
      # that survived looks selected.
      def run_p53(_document, values, _token = nil)
        report = RbBioLab::Assay::Response.p53(values[:expression], viability: values[:viability])
        rows = report.ranked.map { |gene, value| [gene, format("%.2f-fold", value)] }
        Result.table(report.active? ? "p53 activated" : "no p53 response",
                     %w[TARGET CHANGE], rows,
                     notes: [if report.selected?
                               "The surviving pool looks selected"
                             else
                               "No sign " \
                                 "that the surviving pool was selected"
                             end] +
                            report.warnings + report.notes)
      end

      # +readout+: a functional readout, edited against control, with the
      # statistic and the effect size rather than a verdict alone.
      def run_readout(_document, values, _token = nil)
        summary = RbBioLab::Assay::Functional.summarise(
          edited: Array(values[:edited]), control: Array(values[:control_values]),
          readout: (values[:readout] || :expression).to_sym
        )
        Result.report(summary.label,
                      ["Edited: #{summary.edited_mean} ± #{summary.edited_sd}",
                       "Control: #{summary.control_mean} ± #{summary.control_sd}",
                       "Welch t #{summary.t_statistic}, Hedges g #{summary.effect_size}"],
                      notes: summary.warnings + summary.notes)
      end

      # A fraction as a percentage, to two places.
      def percent(value) = "#{(value * 100).round(2)} %"
    end
  end
end
