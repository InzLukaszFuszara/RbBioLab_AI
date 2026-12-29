# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

module RbBioLab
  class CLI
    # The commands that answer what an edit leaves behind, added in v2.7.0:
    # +transcript+, +truncation+, +bystanders+, +regulation+, +silencing+ and
    # +alleles+.
    module Consequence
      private

      # +transcript+: what an allele translates to, and whether it survives.
      def command_transcript(options)
        path = options[:allele] || options[:fasta] or
          raise Error, "give --allele, the edited coding sequence"
        outcome = RbBioLab::Consequence::Protein.assess(
          read_sequence_file(path), junctions: integer_list(options[:junctions]),
                                    intronless: options[:intronless] ? true : false
        )
        return @out.puts(JSON.pretty_generate(outcome.to_h)) if options[:json]

        print_transcript(outcome)
      end

      # One allele, as the command line prints it.
      def print_transcript(outcome)
        @out.puts("#{outcome.residues} residues" \
                  "#{", stop at base #{outcome.stop_at}" if outcome.stop_at}" \
                  "#{", reading frame shifted" if outcome.frameshift?}")
        @out.puts("decay: #{outcome.decay} — #{outcome.reason}")
        outcome.notes.each { |line| @out.puts(line) }
      end

      # A list of integers from a comma-separated flag.
      def integer_list(value) = Array(value).map(&:to_i)

      # A sequence from the user's file, FASTA or plain text.
      def read_sequence_file(path)
        File.read(path).lines.reject { |line| line.start_with?(">") }.join.gsub(/\s+/, "")
      end

      # The protein's domain table, as NAME,ROLE,FROM,TO per line.
      def protein_domains(path)
        return [] if path.nil?

        File.readlines(path).filter_map do |line|
          next if line.strip.empty? || line.start_with?("#")

          name, role, from, to = line.strip.split(",").map(&:strip)
          { name: name, role: role, from: from.to_i, to: to.to_i }
        end
      end

      # +truncation+: what survives a shortened product, and what that risks.
      def command_truncation(options)
        residues = options[:residues_kept] or
          raise Error, "give --residues-kept, the length of the surviving product"
        report = RbBioLab::Consequence::Truncation.assess(
          residues, domains: protein_domains(options[:protein_domains])
        )
        return @out.puts(JSON.pretty_generate(report.to_h)) if options[:json]

        print_truncation(report)
      end

      # One truncation, as the command line prints it.
      def print_truncation(report)
        report.domains.each do |fate|
          @out.puts("#{fate.name} (#{fate.role}, #{fate.from}-#{fate.to}): #{fate.fate} — " \
                    "#{fate.meaning}")
        end
        @out.puts("dominant-negative features present") if report.dominant_negative?
        (report.warnings + report.advice).each { |line| @out.puts(line) }
      end

      # +bystanders+: what a base editor's window does to the protein.
      def command_bystanders(options)
        path = options[:allele] || options[:fasta] or
          raise Error, "give --allele, the coding sequence the window sits in"
        report = RbBioLab::Consequence::Bystander.classify(
          read_sequence_file(path), edits: parse_edits(options[:edits]),
                                    intended: integer_list(options[:intended])
        )
        return @out.puts(JSON.pretty_generate(report.to_h)) if options[:json]

        print_bystanders(report)
      end

      # The edits of --edits, as POSITION:BASE.
      def parse_edits(value)
        Array(value).map do |entry|
          position, base = entry.to_s.split(":")
          raise Error, "an edit is written POSITION:BASE, e.g. 61:G" if base.to_s.empty?

          { position: position.to_i, to: base }
        end
      end

      # One window, as the command line prints it.
      def print_bystanders(report)
        report.changes.each do |change|
          @out.puts("#{change.position}#{change.from}>#{change.to}: #{change.label}" \
                    "#{" (intended)" if change.intended}")
        end
        report.notes.each { |line| @out.puts(line) }
      end

      # +regulation+: what the edit disturbs besides the protein.
      def command_regulation(options)
        path = options[:fasta] or raise Error, "give --fasta, the edited region's own sequence"
        report = RbBioLab::Consequence::Regulatory.assess(
          read_sequence_file(path), chromosome: options[:chromosome] || "seq",
                                    start: options[:start] || 1,
                                    stop: options[:stop] || (options[:start] || 1)
        )
        return @out.puts(JSON.pretty_generate(report.to_h)) if options[:json]

        print_regulation(report)
      end

      # One region, as the command line prints it.
      def print_regulation(report)
        report.findings.each do |finding|
          @out.puts("#{finding.name} #{finding.from}-#{finding.to} (#{finding.overlap}): " \
                    "#{finding.meaning}")
        end
        report.imprinted.each { |locus| @out.puts("IMPRINTED: #{locus[:label]}") }
        (report.warnings + report.advice).each { |line| @out.puts(line) }
      end

      # +silencing+: what a cassette's placement risks.
      def command_silencing(options)
        report = RbBioLab::Consequence::Position.assess(
          site: options[:site] || "aavs1", promoter: options[:promoter] || "EF1a",
          cassette: options[:cassette] && read_sequence_file(options[:cassette]),
          protections: Array(options[:protections])
        )
        return @out.puts(JSON.pretty_generate(report.to_h)) if options[:json]

        print_silencing(report)
      end

      # One placement, as the command line prints it.
      def print_silencing(report)
        @out.puts("#{report.site} under #{report.promoter}")
        @out.puts("#{report.cpg_per_kb} CpG per kilobase in the cassette") if report.cpg_per_kb
        report.protections.each { |element| @out.puts("with #{element[:label]}") }
        (report.risks + report.advice).each { |line| @out.puts(line) }
      end

      # +alleles+: the repair products ranked by what they leave behind.
      def command_alleles(options)
        sequence = load_sequence(options)
        cut = options[:cut_site] or raise Error, "give --cut-site"
        prediction = RbBioLab::Design::RepairOutcome.predict(sequence, cut_site: cut,
                                                                       top: options[:top] || 10)
        ranked = RbBioLab::Consequence::Alleles.rank(
          prediction, cds: sequence.to_s, cut_in_cds: cut,
                      junctions: integer_list(options[:junctions]),
                      domains: protein_domains(options[:protein_domains])
        )
        return @out.puts(JSON.pretty_generate(ranked)) if options[:json]

        print_alleles(ranked)
      end

      # Both rankings, as the command line prints them.
      def print_alleles(ranked)
        @out.puts("by frequency:")
        ranked[:by_frequency].each { |allele| @out.puts("  #{allele_line(allele)}") }
        @out.puts("by consequence:")
        ranked[:by_consequence].each { |allele| @out.puts("  #{allele_line(allele)}") }
        ranked[:notes].each { |line| @out.puts(line) }
      end

      # One allele on one line.
      def allele_line(allele)
        "#{allele[:label]}  #{allele[:classification]}  #{allele[:residues]} residues  " \
          "decay #{allele[:decay]}#{"  DOMINANT-NEGATIVE" if allele[:dominant_negative]}"
      end
    end
  end
end
