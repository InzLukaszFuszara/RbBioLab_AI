# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require "json"
require "optparse"
require_relative "../rbbiolab"
require_relative "cli/options"
require_relative "cli/epigenome"
require_relative "cli/epigenome_editing"
require_relative "cli/proteome"
require_relative "cli/editors"
require_relative "cli/cloning"
require_relative "cli/delivery"
require_relative "cli/validation"
require_relative "cli/model"
require_relative "cli/lab"
require_relative "cli/regulatory"
require_relative "cli/compliance"
require_relative "cli/translational"
require_relative "cli/environment"

module RbBioLab
  # The command-line front end.
  #
  #   rbbiolab guides --fasta examples/HBB_exon1.fa --nuclease SpCas9 --top 10
  #   rbbiolab offtargets --fasta locus.fa --spacer GTTGGCCAATCTACTCCCAG
  #   rbbiolab strategy --gene HBB --consequence missense --inheritance recessive --cell-type hspc
  #   rbbiolab safety --gene HBB --context hspc --delivery rnp
  #   rbbiolab capabilities
  #
  # Every command prints the research-use-only statement on stderr, so it is
  # present in logs without polluting piped output. +--json+ makes any command
  # emit JSON.
  class CLI
    include Options
    include Editors
    include Cloning
    include Delivery
    include Validation
    include Model
    include Lab
    include Regulatory
    include Compliance
    include Translational
    include Environment
    include Epigenome
    include EpigenomeEditing
    include Proteome

    # Commands the CLI understands. A backslash inside %w[] escapes the newline
    # into a word of its own, so the lines are not continued here.
    COMMANDS = %w[strategy guides editors pegrna modulate insert outcomes offtargets donor
                  plasmid digest optimise primers assemble cassette synthesis export
                  payload aav lnp gold vector electroporation animal biodistribution legal
                  amplicon tide cleavage measured structural p53 readout
                  structure complex duplex folding mfe secondary dynamics kinetics view
                  protocol inventory passages register pipeline trail report safety
                  gmo consent privacy committee programme packet
                  milestones gate models studies estimate dossier
                  biosamples chromatin access methylation cpg architecture elements
                  repeats clock effectors tss repress activate
                  writers mark boundary binding
                  proteome protein abundance partners
                  cache capabilities gui version help].freeze

    # :call-seq:
    #   CLI.run(argv, out: $stdout, err: $stderr) -> integer
    #
    # Runs one command and returns the process exit status.
    def self.run(argv, out: $stdout, err: $stderr)
      new(out: out, err: err).run(argv)
    end

    # :call-seq:
    #   CLI.new(out: $stdout, err: $stderr) -> cli
    #
    # Builds a CLI that writes results to +out+ and diagnostics, including the
    # research-use-only statement, to +err+. The streams are injectable so the
    # unit tests and the Cucumber steps can read what a command printed.
    def initialize(out: $stdout, err: $stderr)
      @out = out
      @err = err
    end

    # :call-seq:
    #   run(argv) -> integer
    #
    # Dispatches +argv+. Returns 0 on success, 1 on a handled error and 2 on a
    # usage error.
    def run(argv)
      command = argv.first
      return usage(2) if command.nil? || !COMMANDS.include?(command)

      options = parse(argv.drop(1))
      @err.puts(Safety::RESEARCH_USE_ONLY) unless command == "version"
      send("command_#{command}", options)
      0
    rescue SafetyRefusal => e
      @err.puts("REFUSED: #{e.message}")
      1
    rescue Error, Errno::ENOENT => e
      @err.puts("error: #{e.message}")
      1
    end

    private

    # Prints usage and returns +status+.
    def usage(status)
      @err.puts("Usage: rbbiolab {#{COMMANDS.join("|")}} [options]")
      @err.puts("Try 'rbbiolab help' for the options of each command.")
      status
    end

    # Loads the target sequence named by +--fasta+ or +--genbank+.
    def sequence_from(options, key = :fasta)
      if key == :reference
        path = options[:reference] or raise Error, "give --reference"
        return first_record(path)
      end

      return IO::Genbank.read(options[:genbank]).sequence if options[:genbank]

      path = options[:fasta] or raise Error, "give --fasta or --genbank"
      first_record(path)
    end

    # The first FASTA record of +path+, or an error when the file is empty.
    def first_record(path)
      IO::Fasta.read(path).first or raise FormatError, "no records in #{path}"
    end

    # +strategy+: classify the mechanism and rank the editing strategies.
    def command_strategy(options)
      raise Error, "give --consequence" if options[:consequence].nil?

      plan = RbBioLab.plan_strategy(
        gene: options[:gene] || "the target gene", consequence: options[:consequence],
        cell_type: options[:cell_type] || options[:context] || raise(Error, "give --cell-type"),
        inheritance: options[:inheritance] || :unknown, zygosity: options[:zygosity],
        evidence: options[:evidence] || [], last_exon: options.fetch(:last_exon, false),
        cell_autonomous: options.fetch(:cell_autonomous, true)
      )
      options[:json] ? @out.puts(JSON.pretty_generate(plan.to_h)) : print_plan(plan)
    end

    # The human-readable plan: mechanism, target, strategies, rationale.
    def print_plan(plan)
      @out.puts("gene:      #{plan.gene}")
      @out.puts("mechanism: #{plan.mechanism.mechanism} (#{plan.mechanism.confidence} confidence)")
      @out.puts("target:    #{plan.target.label} — #{plan.target.mode}, #{plan.target.cell_cycle}")
      @out.puts("somatic:   #{plan.somatic[:sufficient] ? "sufficient" : "open question"}")
      @out.puts
      @out.printf("%-36s %-6s %-54s %s\n", "STRATEGY", "SCORE", "MODALITIES", "FROM")
      plan.strategies.each do |candidate|
        @out.printf("%-36s %-6d %-54s %s\n", candidate.label, candidate.score,
                    candidate.modalities.map do |modality|
                      Design::Strategy::MODALITY_LABELS.fetch(modality, modality.to_s)
                    end.join(", "), candidate.available)
      end
      @out.puts
      Gui::Wizard.rationale(plan).each { |sentence| @out.puts("  #{sentence}") }
    end

    # +guides+: design and rank candidates.
    def command_guides(options)
      sequence = sequence_from(options)
      reference = options[:reference] ? IO::Fasta.read(options[:reference]).first.to_s : nil
      design = { gene: options[:gene], context: options[:context],
                 delivery: options[:delivery], intent: options[:intent] }.compact

      variants = options[:variants] ? IO::Vcf.read(options[:variants]) : nil
      ranked = RbBioLab.design_guides(sequence, nuclease: options[:nuclease], top: options[:top],
                                                reference: reference,
                                                max_mismatches: options[:max_mismatches],
                                                design: design.empty? ? nil : design,
                                                variants: variants,
                                                chromosome: options[:chromosome],
                                                sample: options[:sample],
                                                chromatin: chromatin_from(options))
      if options[:json]
        @out.puts JSON.pretty_generate(ranked.map { |e| guide_hash(e) })
      else
        print_guide_table(ranked)
      end
    end

    # +offtargets+: scan a reference, or a whole genome, for one protospacer.
    def command_offtargets(options)
      raise Error, "give --spacer" if options[:spacer].nil?

      guide = Design::Guide.new(spacer: options[:spacer], pam: "NGG", start: 0,
                                stop: options[:spacer].length, strand: :plus,
                                nuclease: options[:nuclease])
      options[:genome] ? genome_offtargets(guide, options) : slice_offtargets(guide, options)
    end

    # An off-target scan over a reference held in memory.
    def slice_offtargets(guide, options)
      reference = sequence_from(options, :reference).to_s
      hits = Design::OffTarget.scan(guide, reference, max_mismatches: options[:max_mismatches],
                                                      max_bulge: options[:max_bulge] || 0)
      if options[:json]
        @out.puts JSON.pretty_generate(hits.map(&:to_h))
      else
        print_offtarget_table(hits.map { |hit| [nil, hit.position, hit] }, options[:top])
      end
    end

    # A genome-wide scan, read record by record so memory stays flat.
    def genome_offtargets(guide, options)
      entries = Design::OffTarget.scan_file(guide, options[:genome],
                                            max_mismatches: options[:max_mismatches],
                                            max_bulge: options[:max_bulge] || 0,
                                            top: options[:top] || 50)
      if options[:json]
        @out.puts JSON.pretty_generate(entries.map { |entry|
          entry[:hit].to_h.merge(record: entry[:record], position: entry[:position])
        })
      else
        print_offtarget_table(entries.map { |entry| [entry[:record], entry[:position], entry[:hit]] },
                              options[:top])
      end
    end

    # The off-target table, with the record column when a genome was scanned.
    def print_offtarget_table(rows, top)
      rows = rows.first(top) if top
      named = rows.any? { |record, _position, _hit| record }
      @out.printf("%s%-10s %-6s %-4s %-22s %-26s %-6s\n", named ? "RECORD      " : "",
                  "POSITION", "STRAND", "MM", "BULGE", "PROTOSPACER", "SCORE")
      rows.each do |record, position, hit|
        @out.printf("%s%-10d %-6s %-4d %-22s %-26s %.4f\n", named ? record.to_s.ljust(12) : "",
                    position, hit.strand, hit.mismatches, hit.bulge_label || "—",
                    hit.protospacer, hit.score)
      end
    end

    # +version+: print the version.
    def command_version(_options) = @out.puts(RbBioLab::VERSION)

    # +help+: print the option summary.
    def command_help(_options)
      @out.puts(help_commands)
      @out.puts(help_options)
    end

    # The command list of +rbbiolab help+.
    def help_commands
      <<~TEXT
        Usage: rbbiolab <command> [options]

        Commands:
          strategy      classify the disease mechanism and rank editing strategies
          guides        design and rank guide candidates for a target sequence
          editors       base-editor designs for one substitution
          pegrna        prime-editing designs for a substitution, insertion or deletion
          modulate      CRISPRa, CRISPRi or epigenome guides against a TSS
          effectors     the repressor and activator domains, and what each was shown to do
          tss           a gene's transcription start sites, and whether one can be chosen
          repress       guides for a repressor, placed against the start site
          activate      guides for an activator, placed against the start site
          writers       the writers and erasers, and how durable each one was shown to be
          mark          a plan for writing or erasing a mark, with what else is in reach
          boundary      what targeting a domain boundary means: every gene in the domain
          binding       where a dead Cas protein binds, which is not where a nuclease cuts
          proteome      which source provides which proteome data, and on what terms
          protein       what a protein is made of, from your own UniProt download
          abundance     how much protein there is in one tissue, and where in the cell
          partners      what a protein associates with, and what complexes it sits in
          insert        a large insertion through a serine integrase
          outcomes      predicted repair products at a cut site
          offtargets    scan a reference, or a whole genome, for one protospacer
          gold          a CRISPR-Gold particle for a tissue, with its published dose
          legal         the regulatory path for a somatic design in a jurisdiction
          protocol      build or revise a versioned protocol
          inventory     add to, take from or list the freezer
          passages      a lineage's passages, in population doublings
          register      the project's graph and where it is incomplete
          pipeline      write a Nextflow or Snakemake workflow
          trail         seal an audit trail, or verify a sealed one
          report        export the record behind an experiment, as HTML or PDF
          synthesis     what makes a sequence hard to order from a vendor
          gmo           whether the work makes a modified organism, and what follows
          consent       what a consent record carries, and what is missing
          privacy       where the project's genetic data sits, and on what ground
          committee     which committee decides, and what it is owed
          programme     what a development programme has to produce
          packet        assemble the committee submission packet
          safety        run the safety gate on a design
          cache         report what the local reference-data cache holds
          capabilities  report native, render and GUI capabilities
          gui           start the GTK4 application
          version       print the version
      TEXT
    end

    # The option list of +rbbiolab help+, built from the one declaration of
    # each flag, so a flag cannot be added without appearing here and a flag
    # that was removed cannot linger.
    def help_options
      ["Options:", *option_lines,
       "Nucleases: #{Design::Nuclease.names.join(", ")}"].join("\n")
    end

    # One ranked entry as a hash, for +--json+.
    def guide_hash(entry)
      assessment = entry[:assessment]
      entry[:guide].to_h.merge(
        status: assessment&.status,
        variant_reasons: assessment ? assessment.reasons : [],
        on_target: entry[:on_target].round(4),
        specificity: entry[:specificity].round(4),
        rank_score: entry[:rank_score].round(4),
        chromatin: entry[:chromatin]&.to_h,
        off_targets: entry[:off_targets].first(20).map(&:to_h)
      )
    end

    # The human-readable candidate table.
    def print_guide_table(ranked)
      assessed = ranked.any? { |entry| entry[:assessment] }
      read = ranked.any? { |entry| entry[:chromatin] }
      @out.printf("%-26s %-8s %-6s %-9s %-7s %-7s %-4s%s%s\n",
                  "SPACER", "PAM", "STRAND", "START", "ON-TGT", "SPEC", "OFF",
                  read ? " CHROMATIN" : "", assessed ? " PATIENT" : "")
      ranked.each do |entry|
        guide = entry[:guide]
        @out.printf("%-26s %-8s %-6s %-9d %-7.3f %-7.3f %-4d%s%s\n",
                    guide.spacer, guide.pam, guide.strand, guide.start,
                    entry[:on_target], entry[:specificity], entry[:off_targets].length,
                    read ? " #{entry[:chromatin]&.column || "no data"}" : "",
                    assessed ? " #{entry[:assessment]&.status || "valid"}" : "")
      end
      print_chromatin_notes(ranked) if read
      print_variant_notes(ranked) if assessed
    end

    # The reasons a patient's variants invalidated or altered a candidate.
    def print_variant_notes(ranked)
      noted = ranked.reject { |entry| entry[:assessment].nil? || entry[:assessment].status == :valid }
      return if noted.empty?

      @out.puts
      noted.each do |entry|
        @out.puts("#{entry[:guide].spacer}: #{entry[:assessment].status}")
        entry[:assessment].reasons.each { |reason| @out.puts("  #{reason}") }
      end
    end
  end
end
