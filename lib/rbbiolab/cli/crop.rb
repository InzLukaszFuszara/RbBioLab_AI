# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

module RbBioLab
  class CLI
    # The commands of the crop module, added in v3.4.0: +genomes+,
    # +homoeologs+, +excise+ and +ebe+.
    #
    # +homoeologs+ is the one the module exists for: in bread wheat a gene is
    # three genes, and a spacer checked against one of them has answered for a
    # third of the locus.
    module Crop
      private

      # +genomes+: the crop reference genomes, their ploidy and what is missing.
      def command_genomes(options)
        genomes = options[:crop] ? [RbBioLab::Crop::Genomes[options[:crop]]] : RbBioLab::Crop::Genomes.all
        return @out.puts(JSON.pretty_generate(genomes.map(&:to_h))) if options[:json]

        genomes.each do |genome|
          @out.puts(genome.headline)
          @out.puts("  assembly:    #{genome.assembly} (#{genome.accession})")
          @out.puts("  from:        #{genome.provider}")
          @out.puts("  chromosomes: #{genome.chromosomes || "no karyotype in this assembly's record"}")
          genome.subgenomes.each { |name| @out.puts("  subgenome:   #{name}") }
          genome.missing.each { |name| @out.puts("  NOT HERE:    #{name}") }
          genome.notes.each { |note| @out.puts("  #{note}") }
        end
      end

      # +homoeologs+: one spacer across every copy of the gene.
      def command_homoeologs(options)
        spacer = options[:spacer] or raise Error, "give --spacer"
        copies = options[:gene_copies] or
          raise Error, "give --gene-copies label=path, one per copy of the gene"
        opened = copies.to_h { |label, path| [label.to_s, IO::Fasta.read(path).first] }
        report = RbBioLab::Crop::Homoeologs.compare(
          spacer, copies: opened, nuclease: options[:nuclease] || "SpCas9",
                  max_mismatches: options[:max_mismatches] || 5
        )
        return @out.puts(JSON.pretty_generate(report.to_h)) if options[:json]

        @out.puts(report.summary)
        report.matches.each { |match| @out.puts("  #{match.sentence}") }
        @out.puts("misses: #{report.missed.map(&:copy).join(", ")}") unless report.complete?
        report.notes.each { |note| @out.puts(note) }
      end

      # +excise+: the deletion a pair of cuts leaves, or the pairs available.
      def command_excise(options)
        sequence = sequence_from(options)
        return excise_plan(sequence, options) if options[:left_spacer] && options[:right_spacer]

        pairs = RbBioLab::Crop::Excision.pairs(
          sequence, nuclease: options[:nuclease] || "SpCas9",
                    between: excise_range(options[:deletion]), within: excise_region(options)
        )
        kept = pairs.first(options[:top] || 10)
        if options[:json]
          return @out.puts(JSON.pretty_generate(kept.map do |pair|
            { deleted: pair[:deleted], left: pair[:left].to_h, right: pair[:right].to_h }
          end))
        end

        kept.each do |pair|
          @out.puts("#{pair[:deleted]} bp: #{pair[:left].spacer} (#{pair[:left].strand}) .. " \
                    "#{pair[:right].spacer} (#{pair[:right].strand})")
        end
        @out.puts("#{pairs.length} pair(s) in range; run again with --left-spacer and " \
                  "--right-spacer for the junction")
      end

      # The plan for the chosen pair.
      def excise_plan(sequence, options)
        guides = Design::GuideFinder.new.candidates(sequence,
                                                    nuclease: options[:nuclease] || "SpCas9")
        left = excise_guide(guides, options[:left_spacer])
        right = excise_guide(guides, options[:right_spacer])
        plan = RbBioLab::Crop::Excision.plan(left, right, sequence: sequence)
        return @out.puts(JSON.pretty_generate(plan.to_h)) if options[:json]

        @out.puts(plan.summary)
        @out.puts("cuts at #{plan.left_cut} and #{plan.right_cut}, protospacers #{plan.spacing} bp apart")
        @out.puts("junction: #{plan.junction}")
        plan.outcomes.each { |line| @out.puts("  also: #{line}") }
        plan.notes.each { |line| @out.puts(line) }
      end

      # One guide by its spacer.
      def excise_guide(guides, spacer)
        wanted = spacer.to_s.upcase
        guides.find { |guide| guide.spacer.to_s.upcase == wanted } ||
          raise(Error, "#{wanted} is not a site with this nuclease's PAM in this sequence")
      end

      # The region both cuts must fall in, from the 1-based --start and --stop.
      def excise_region(options)
        return nil if options[:start].nil? && options[:stop].nil?

        from = (options[:start] || 1).to_i - 1
        to = (options[:stop] || options[:start]).to_i - 1
        raise Error, "the region ends before it starts: #{from + 1}-#{to + 1}" if to < from

        from..to
      end

      # The deletion sizes to look for.
      def excise_range(text)
        return 20..100 if text.to_s.empty?

        from, to = text.to_s.split("-", 2).map { |part| Integer(part, exception: false) }
        raise Error, "write --deletion as FROM-TO in bases, e.g. 40-60" if from.nil? || to.nil?

        from..to
      end

      # +ebe+: the named elements of a promoter, and the guides that cut them.
      def command_ebe(options)
        sequence = sequence_from(options)
        report = RbBioLab::Crop::Elements.locate(ebe_elements(options), sequence,
                                                 start_site: options[:start_site]&.pred)
        guides = Design::GuideFinder.new.candidates(sequence,
                                                    nuclease: options[:nuclease] || "SpCas9")
        overlaps = RbBioLab::Crop::Elements.overlaps(guides, report).select(&:breaks_element?)
        return ebe_json(report, overlaps) if options[:json]

        ebe_text(report, overlaps)
      end

      # The elements named on the command line.
      def ebe_elements(options)
        elements = options[:elements] or
          raise Error, "give --elements name=sequence, from the paper that published them"
        elements.map do |name, bases|
          RbBioLab::Crop::Elements::Element.new(name: name.to_s, sequence: bases.to_s)
        end
      end

      # The machine-readable answer.
      def ebe_json(report, overlaps)
        cutting = overlaps.map do |overlap|
          { spacer: overlap.guide.spacer.to_s, cut: overlap.guide.cut_site,
            verdict: overlap.verdict }
        end
        @out.puts(JSON.pretty_generate({ elements: report.to_h, cutting: cutting }))
      end

      # The answer as the terminal shows it.
      def ebe_text(report, overlaps)
        @out.puts(report.summary)
        report.found.each { |hit| @out.puts("  #{hit.sentence}") }
        report.absent.each { |element| @out.puts("  #{element.name}: not in this sequence") }
        overlaps.each do |overlap|
          @out.puts("#{overlap.guide.spacer} (#{overlap.guide.strand}, " \
                    "cut #{overlap.guide.cut_site}): #{overlap.verdict}")
        end
        report.notes.each { |note| @out.puts(note) }
      end
    end
  end
end
