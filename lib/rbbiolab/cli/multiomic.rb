# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

module RbBioLab
  class CLI
    # The commands of the multi-omic validation module, added in v2.9.0:
    # +assays+, +phasing+, +peptides+ and +mosaic+.
    #
    # Each prints what its answer cannot settle alongside what it can, because
    # that is the half of a validation plan that is usually missing.
    module Multiomic
      private

      # +assays+: what each experiment settles, and what it does not.
      def command_assays(options)
        catalogue = RbBioLab::Validation::Catalogue
        return command_assay_plan(options, catalogue) if options[:assays]

        entries = options[:family] ? catalogue.family(options[:family]) : catalogue.all
        return @out.puts(JSON.pretty_generate(entries.map(&:to_h))) if options[:json]

        entries.each { |assay| print_assay(assay) }
        @out.puts(catalogue::SILENCE_IS_NOT_AN_ANSWER)
      end

      # A plan built from several assays.
      def command_assay_plan(options, catalogue)
        answer = catalogue.plan(options[:aim] || "the question this plan is for",
                                assays: Array(options[:assays]))
        return @out.puts(JSON.pretty_generate(answer)) if options[:json]

        @out.puts(answer[:question])
        answer[:assays].each { |assay| @out.puts("  #{assay[:label]}: #{assay[:settles]}") }
        @out.puts("left over:")
        answer[:left_over].each { |line| @out.puts("  #{line}") }
        answer[:notes].each { |line| @out.puts(line) }
      end

      # One assay, as the command line prints it.
      def print_assay(assay)
        @out.puts("#{assay.name}  #{assay.label}  (#{assay.family})")
        @out.puts("  measures: #{assay.measures}")
        @out.puts("  material: #{assay.material}")
        @out.puts("  settles:  #{assay.settles}")
        @out.puts("  cannot:   #{assay.cannot}")
      end

      # +phasing+: the long-read run that puts sequence and methylation on one
      # molecule.
      def command_phasing(options)
        locus = options[:locus] or raise Error, "give --locus, the locus the run is for"
        plan = RbBioLab::Validation::LongRead.plan(
          locus: locus, platform: options[:platform] || :nanopore,
          span: options[:span] || 20_000, subclone: options[:subclone]
        )
        return @out.puts(JSON.pretty_generate(plan.to_h)) if options[:json]

        print_phasing(plan)
      end

      # +modified+: the modified bases a basecaller wrote into the reads.
      def command_modified(options)
        path = options[:alignment] or raise Error, "give --alignment, a SAM file of reads"
        report = RbBioLab::Validation::ModifiedBases.read(
          path, threshold: options[:call_threshold] || 0.8
        )
        return @out.puts(JSON.pretty_generate(modified_hash(report))) if options[:json]

        print_modified(report)
      end

      # The calls, read by read, as the command line prints them.
      def print_modified(report)
        @out.puts("READS       #{report.reads} alignment(s), #{report.skipped} left out")
        @out.puts("CALLED      #{report.counted(:modified)} modified, " \
                  "#{report.counted(:unmodified)} unmodified, " \
                  "#{report.counted(:no_call)} no call")
        report.calls.each do |call|
          @out.puts(format("CALL        %s %s:%d %s %.3f %s (%s)", call.read, call.reference,
                           call.position, call.strand, call.probability, call.call,
                           call.modification))
        end
        pattern = RbBioLab::Validation::ModifiedBases.pattern(report)
        pattern[:reads].each { |read| @out.puts("READ        #{read}") }
        @out.puts("POSITIONS   #{pattern[:positions].join(", ")}") if pattern[:positions].any?
        report.notes.each { |note| @out.puts("NOTE        #{note}") }
        report.limits.each { |limit| @out.puts("LIMIT       #{limit}") }
      end

      # The report as the +--json+ flag prints it.
      def modified_hash(report)
        { reads: report.reads, skipped: report.skipped, threshold: report.threshold,
          calls: report.calls.map(&:to_h), notes: report.notes, limits: report.limits }
      end

      # The phasing plan, as the command line prints it.
      def print_phasing(plan)
        @out.puts("#{plan.locus} on #{plan.platform}, reads spanning #{plan.span} bases")
        @out.puts("coverage: #{plan.coverage[:per_locus]}x at the locus, " \
                  "#{plan.coverage[:per_allele]}x per allele")
        @out.puts("  #{plan.coverage[:note]}")
        plan.steps.each_with_index { |step, index| @out.puts("  #{index + 1}. #{step}") }
        plan.warnings.each { |line| @out.puts(line) }
      end

      # +peptides+: whether a targeted assay can see the edited region at all.
      def command_peptides(options)
        path = options[:residues] or
          raise Error, "give --residues, the protein's sequence from your own file"
        region = options[:region] or
          raise Error, "give --region, the residues the edit changed, e.g. 140-160"
        answer = RbBioLab::Validation::Proteotypic.cover(
          read_residues(path), region: residue_range(region),
                               protease: options[:protease] || :trypsin,
                               missed: options[:missed] || 1,
                               proteome: peptide_proteome(options[:proteome])
        )
        return @out.puts(JSON.pretty_generate(answer)) if options[:json]

        print_peptides(answer)
      end

      # The residues a +FIRST-LAST+ argument names.
      def residue_range(text)
        first, last = text.to_s.split("-", 2)
        raise Error, "--region is written FIRST-LAST, e.g. 140-160" if last.nil?

        Range.new(Integer(first, 10), Integer(last, 10))
      rescue ArgumentError
        raise Error, "--region takes whole numbers, as in 140-160"
      end

      # The proteome the uniqueness check reads, where one was given.
      def peptide_proteome(path)
        return nil if path.nil?

        RbBioLab::Immunogenicity::Neoantigens.read_proteome(path)
      end

      # The coverage answer, as the command line prints it.
      def print_peptides(answer)
        @out.puts("#{answer[:peptides]} peptide(s) after #{answer[:protease]} digestion; " \
                  "#{answer[:covering].length} cover residues #{answer[:region]}, " \
                  "#{answer[:usable].length} of them usable")
        answer[:covering].each { |peptide| @out.puts(peptide_line(peptide, answer[:unique])) }
        answer[:alternatives].each do |other|
          @out.puts("try #{other[:protease]}: #{other[:usable]} usable peptide(s) — " \
                    "#{other[:note]}")
        end
        answer[:notes].each { |line| @out.puts(line) }
      end

      # One peptide on one line.
      def peptide_line(peptide, unique)
        shared = unique && unique[peptide[:sequence]] == false
        "  #{peptide[:sequence]} #{peptide[:start]}-#{peptide[:stop]} " \
          "#{peptide[:residues]} residues#{" usable" if peptide[:usable]}" \
          "#{"  shared with another protein" if shared}" \
          "#{"  #{peptide[:caution]}" if peptide[:caution]}"
      end

      # +mosaic+: what a bulk mean is consistent with.
      def command_mosaic(options)
        mean = options[:mean] or
          raise Error, "give --mean, the bulk value you measured"
        answer = RbBioLab::Validation::Mosaic.assess(
          mean, readout: options[:readout] || "expression", maximum: options[:maximum] || 1.0
        )
        return @out.puts(JSON.pretty_generate(answer)) if options[:json]

        print_mosaic(answer)
      end

      # The distributions, as the command line prints them.
      def print_mosaic(answer)
        @out.puts("a bulk #{answer[:readout]} of #{answer[:mean]} is consistent with:")
        answer[:readings].each do |reading|
          @out.puts("  #{reading[:description]}: #{(reading[:fraction] * 100).round(1)} % of " \
                    "cells at #{reading[:per_cell]}")
          @out.puts("    #{reading[:meaning]}")
        end
        @out.puts("settled by:")
        answer[:settled_by].each { |line| @out.puts("  #{line}") }
        answer[:notes].each { |line| @out.puts(line) }
      end
    end
  end
end
