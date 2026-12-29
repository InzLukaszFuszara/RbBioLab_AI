# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

module RbBioLab
  class CLI
    # The commands of the analysis-pipeline module, added in v2.10.0: +tools+,
    # +database+, +methylome+, +spectra+ and +provenance+.
    #
    # +database+ is the one that matters. The others write workflows; that one
    # writes the search database without which the peptides spanning an edit
    # have nothing to match against.
    module Analysis
      private

      # +tools+: the programs, with the licence of each.
      def command_tools(options)
        tools = RbBioLab::Analysis::Tools
        return command_tool_route(options, tools) if options[:stage]
        return command_one_tool(options, tools) if options[:tool]

        entries = tools.all
        return @out.puts(JSON.pretty_generate(entries.map(&:to_h))) if options[:json]

        entries.each { |tool| @out.puts(tool_line(tool)) }
        @out.puts(tools::NOTHING_IS_BUNDLED)
      end

      # The open route for one stage, with the licensed alternatives beside it.
      def command_tool_route(options, tools)
        answer = tools.route(options[:stage])
        return @out.puts(JSON.pretty_generate(answer)) if options[:json]

        @out.puts("#{answer[:stage]}:")
        answer[:open].each { |tool| @out.puts("  open      #{tool[:label]} (#{tool[:licence]})") }
        answer[:licensed].each do |tool|
          @out.puts("  licensed  #{tool[:label]} (#{tool[:licence]}) — #{tool[:note]}")
        end
        answer[:notes].each { |line| @out.puts(line) }
      end

      # One program, in full.
      def command_one_tool(options, tools)
        tool = tools[options[:tool]]
        return @out.puts(JSON.pretty_generate(tool.to_h)) if options[:json]

        @out.puts(tool_line(tool))
        @out.puts("  #{tool.note}")
        @out.puts("  #{tool.home}") if tool.home
        @out.puts(tools::THE_PROBLEM_IS_HANDED_ON) unless tool.open?
      end

      # One program on one line.
      def tool_line(tool)
        "#{tool.name}  #{tool.label}  #{tool.stage}  #{tool.licence}" \
          "#{"  (your own licence needed)" unless tool.open?}  #{tool.what}"
      end

      # +database+: the search database with the patient's alleles and every
      # predicted edit product in it.
      def command_database(options)
        builder = RbBioLab::Analysis::VariantFasta
        entries = builder.build(
          reference: options[:proteome] ? read_fasta_entries(options[:proteome]) : [],
          alleles: options[:alleles] ? read_variant_entries(options[:alleles]) : [],
          patient: options[:patient_alleles] ? read_variant_entries(options[:patient_alleles]) : [],
          label: options[:label]
        )
        answer = if options[:database]
                   builder.write(entries, options[:database])
                 else
                   builder.summary(entries)
                 end
        return @out.puts(JSON.pretty_generate(answer)) if options[:json]

        print_database(answer, entries)
      end

      # The database, as the command line prints it.
      def print_database(answer, entries)
        @out.puts("#{answer[:entries]} sequence(s), #{answer[:residues]} residues, " \
                  "sha256 #{answer[:sha256]}")
        answer[:provenance].each { |kind, count| @out.puts("  #{kind}: #{count}") }
        @out.puts("written to #{answer[:path]}") if answer[:path]
        entries.reject { |entry| entry.provenance == :reference }
               .first(20).each { |entry| @out.puts("  #{entry.header}") }
        answer[:notes].each { |line| @out.puts(line) }
      end

      # The records of a FASTA the user downloaded.
      def read_fasta_entries(path)
        records(path).map do |header, sequence|
          identifier, description = header.split(" ", 2)
          { identifier: identifier, description: description.to_s, sequence: sequence }
        end
      end

      # The records of a variant file, which may hold residues or a coding
      # sequence; bases alone decide which.
      def read_variant_entries(path)
        records(path).map do |header, sequence|
          key = sequence.match?(/\A[ACGTUN\s]+\z/i) ? :cds : :residues
          { :name => header.split(" ", 2).first, key => sequence }
        end
      end

      # The records of a FASTA file, as header and sequence pairs.
      def records(path)
        text = File.read(path)
        raise Error, "#{path} holds no FASTA record" unless text.include?(">")

        text.split(">").reject { |block| block.strip.empty? }.map do |block|
          header, *lines = block.lines
          [header.strip, lines.join.gsub(/\s+/, "")]
        end
      end

      # +methylome+: one epigenetics workflow, written out.
      def command_methylome(options)
        name = options[:workflow] || "methylation"
        answer = RbBioLab::Analysis::Epigenetics.workflow(name)
        return @out.puts(JSON.pretty_generate(answer)) if options[:json]

        @out.puts("#{answer[:label]}: #{answer[:answers]}")
        answer[:tools].each { |tool| @out.puts("  #{tool[:label]} (#{tool[:licence]})") }
        @out.puts("decisions that change the answer:")
        answer[:decisions].each { |line| @out.puts("  #{line}") }
        @out.puts("still needed:")
        answer[:needs].each { |line| @out.puts("  #{line}") }
        answer[:notes].each { |line| @out.puts(line) }
      end

      # +spectra+: the search and quantification route for an acquisition mode.
      def command_spectra(options)
        answer = RbBioLab::Analysis::Proteomics.plan(
          mode: options[:acquisition] || "dda", licensed: Array(options[:licensed]),
          database: options[:database]
        )
        return @out.puts(JSON.pretty_generate(answer)) if options[:json]

        @out.puts("#{answer[:label]}: #{answer[:settles]}")
        @out.puts("cannot: #{answer[:cannot]}")
        answer[:search].each { |tool| @out.puts("  search        #{tool[:label]}") }
        answer[:quantification].each { |tool| @out.puts("  quantify      #{tool[:label]}") }
        answer[:fdr].each { |level, meaning| @out.puts("  fdr #{level}: #{meaning}") }
        answer[:notes].each { |line| @out.puts(line) }
      end

      # +provenance+: what the run's record holds and what it is missing.
      def command_provenance(options)
        answer = RbBioLab::Analysis::Provenance.check(
          images: options[:images] || {}, tool_versions: options[:models],
          database: options[:database], parameters: options[:parameters_file],
          reference: options[:reference], command: options[:notes]
        )
        return @out.puts(JSON.pretty_generate(answer)) if options[:json]

        @out.puts(answer[:complete] ? "the record is complete" : "the record is incomplete")
        answer[:missing].each { |key, why| @out.puts("  missing #{key}: #{why}") }
        answer[:unpinned].each { |tool| @out.puts("  not pinned: #{tool}") }
        answer[:notes].each { |line| @out.puts(line) }
      end
    end
  end
end
