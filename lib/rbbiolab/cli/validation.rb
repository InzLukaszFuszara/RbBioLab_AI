# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

module RbBioLab
  class CLI
    # The commands of the validation layer: +amplicon+, +tide+, +cleavage+,
    # +offtargets_measured+, +structural+, +p53+ and +readout+.
    module Validation
      private

      # +amplicon+: editing rate from a FASTQ of an edited amplicon.
      def command_amplicon(options)
        reads = RbBioLab::IO::Fastq.read(options[:fastq] || raise(Error, "give --fastq"))
        amplicon = amplicon_sequence(options)
        report = RbBioLab::Assay::Amplicon.analyse(
          reads, amplicon: amplicon, cut_site: cut_site_for(options),
                 donor: options[:donor], window: options[:window] || RbBioLab::Assay::Amplicon::WINDOW
        )
        print_amplicon(report)
      end

      # The amplicon report, allele table and all.
      def print_amplicon(report)
        @out.puts("READS       #{report.analysed} analysed, #{report.discarded} discarded")
        @out.puts("EDITED      #{(report.efficiency * 100).round(2)} %")
        @out.puts("HDR / NHEJ  #{(report.hdr_fraction * 100).round(2)} % / " \
                  "#{(report.nhej_fraction * 100).round(2)} %")
        @out.puts("FRAMESHIFT  #{(report.frameshift_fraction * 100).round(2)} % of edits")
        report.spectrum.each { |net, count| @out.puts(format("SPECTRUM    %+d  %d read(s)", net, count)) }
        report.ranked.each do |allele|
          @out.puts(format("ALLELE      %-28s %7d  %6.2f %%", allele.label, allele.count,
                           allele.fraction * 100))
        end
        report.warnings.each { |warning| @out.puts("WARNING     #{warning}") }
        report.notes.each { |note| @out.puts("NOTE        #{note}") }
      end

      # +tide+: indel fractions from a pair of Sanger traces.
      def command_tide(options)
        control = RbBioLab::Assay::Sanger.read(options[:control] || raise(Error, "give --control"))
        sample = RbBioLab::Assay::Sanger.read(options[:sample] || raise(Error, "give --sample"))
        result = RbBioLab::Assay::Tide.decompose(control: control, sample: sample,
                                                 cut_base: cut_site_for(options))
        @out.puts("EDITED      #{(result.efficiency * 100).round(2)} %")
        @out.puts("FRAMESHIFT  #{(result.frameshift * 100).round(2)} %")
        @out.puts("FIT         R² #{result.fit}, upstream aberrance #{result.upstream_aberrance}")
        result.ranked.each { |size, value| @out.puts(format("INDEL       %+d  %6.2f %%", size, value * 100)) }
        result.warnings.each { |warning| @out.puts("WARNING     #{warning}") }
        result.notes.each { |note| @out.puts("NOTE        #{note}") }
      end

      # +cleavage+: T7E1 or Surveyor from band intensities.
      def command_cleavage(options)
        bands = Array(options[:bands])
        raise Error, "give --bands parent,cleaved1,cleaved2" if bands.length < 2

        result = RbBioLab::Assay::MismatchCleavage.quantify(
          parent: bands.first, cleaved: bands.drop(1), enzyme: options[:enzyme] || :t7e1
        )
        @out.puts("CLEAVED     #{(result.cleaved_fraction * 100).round(2)} % of the lane")
        @out.puts("INDEL       #{result.percent} %")
        result.warnings.each { |warning| @out.puts("WARNING     #{warning}") }
        result.notes.each { |note| @out.puts("NOTE        #{note}") }
      end

      # +measured+: an off-target assay table, read in and ranked.
      def command_measured(options)
        assay = options[:assay] or raise Error, "give --assay guide_seq, circle_seq, discover_seq or rhampseq"
        import = RbBioLab::Assay::EmpiricalOffTarget.import(assay.to_sym,
                                                            options[:table] || raise(Error, "give --table"),
                                                            guide: options[:spacer])
        @out.puts("ON TARGET   #{import.on_target&.locus}")
        @out.puts("OFF TARGET  #{import.off_target_count} site(s) above background")
        import.ranked.each do |site|
          @out.puts(format("SITE        %-20s %-24s %8s %s", site.locus, site.sequence,
                           site.evidence.round(4), site.gene))
        end
        import.warnings.each { |warning| @out.puts("WARNING     #{warning}") }
        import.notes.each { |note| @out.puts("NOTE        #{note}") }
      end

      # +structural+: large deletions, translocations and the rest, from a
      # table of split alignments.
      def command_structural(options)
        rows = alignment_rows(options[:table] || raise(Error, "give --table"))
        report = RbBioLab::Assay::Structural.detect(
          rows, cut_sites: [{ chromosome: rows.first[:chromosome], position: cut_site_for(options) }],
                donor: options[:donor]
        )
        @out.puts("READS       #{report.total} alignment(s), #{(report.fraction * 100).round(2)} % " \
                  "carry a structural event")
        report.findings.each do |finding|
          @out.puts(format("EVENT       %-20s %-28s %6d read(s) %6.2f %%", finding.kind,
                           finding.locus, finding.reads, finding.fraction * 100))
        end
        report.warnings.each { |warning| @out.puts("WARNING     #{warning}") }
        report.notes.each { |note| @out.puts("NOTE        #{note}") }
      end

      # The alignment table: one row per read, columns matched by name.
      def alignment_rows(path)
        lines = File.readlines(path, chomp: true).reject { |line| line.empty? || line.start_with?("#") }
        header = lines.first.split(",").map { |name| name.strip.downcase.to_sym }
        lines.drop(1).map do |line|
          row = header.zip(line.split(",", -1).map(&:strip)).to_h
          row.each { |key, value| row[key] = nil if value.nil? || value.empty? }
          %i[start stop mate_start].each { |key| row[key] = row[key]&.to_i }
          row
        end
      end

      # +p53+: whether the pathway answered the cut.
      def command_p53(options)
        expression = options[:expression] or raise Error, "give --expression GENE=FOLD,GENE=FOLD"
        report = RbBioLab::Assay::Response.p53(expression, viability: options[:viability])
        @out.puts("PATHWAY     #{report.active? ? "activated" : "no response"}")
        @out.puts("SELECTION   #{report.selected? ? "the surviving pool looks selected" : "no sign"}")
        report.ranked.each { |gene, value| @out.puts(format("TARGET      %-10s %.2f-fold", gene, value)) }
        report.warnings.each { |warning| @out.puts("WARNING     #{warning}") }
        report.notes.each { |note| @out.puts("NOTE        #{note}") }
      end

      # +readout+: a functional readout, edited against control.
      def command_readout(options)
        edited = Array(options[:edited])
        control = Array(options[:control_values])
        raise Error, "give --edited and --control-values" if edited.empty? || control.empty?

        summary = RbBioLab::Assay::Functional.summarise(edited: edited, control: control,
                                                        readout: (options[:readout] || :expression).to_sym)
        @out.puts("RESULT      #{summary.label}")
        @out.puts("GROUPS      #{summary.edited_mean} ± #{summary.edited_sd} vs " \
                  "#{summary.control_mean} ± #{summary.control_sd}")
        @out.puts("STATISTIC   Welch t #{summary.t_statistic}, Hedges g #{summary.effect_size}")
        summary.warnings.each { |warning| @out.puts("WARNING     #{warning}") }
        summary.notes.each { |note| @out.puts("NOTE        #{note}") }
      end

      # The amplicon's bases, from a FASTA file or straight from the flag.
      def amplicon_sequence(options)
        return options[:amplicon] if options[:amplicon]
        raise Error, "give --amplicon or --fasta" unless options[:fasta]

        RbBioLab::IO::Fasta.read(options[:fasta]).first.to_s
      end

      # The cut site, which every command in this layer needs.
      def cut_site_for(options)
        options[:position] or raise Error, "give --position, the 0-based cut site"
      end
    end
  end
end
