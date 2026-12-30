# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require_relative "form"
require_relative "result"

module RbBioLab
  module Gui
    # The windows of the analysis-pipeline module, added in v2.10.0: the
    # programs with their licences, the search database, the epigenetics
    # workflows, the proteomics route and the record a run has to carry.
    #
    # What these windows hold to:
    #
    # * **Nothing is bundled and nothing is run.** Every program is listed with
    #   its licence, and the workflow windows say in their notes that these are
    #   files for somebody else to run — true of the pipeline writer since
    #   v0.9.
    # * **A program somebody else has to licence is never on the default
    #   path.** MSFragger is academic-use-only and DIA-NN has required a paid
    #   licence since 1.9.2, so a window names them only where the user has
    #   said they have licensed them, and says why they are there.
    # * **The search database is part of the method.** The database window says
    #   on every answer that a peptide absent from the database is not
    #   identified, so the edited region comes back as nothing found rather
    #   than as absent.
    # * **The database is the patient's own data.** It holds their alleles, so
    #   it stays in the local project store: no window offers to send it
    #   anywhere, and the note says a search on somebody else's service would.
    # * **An image named by tag is not pinned**, and the record window says so
    #   rather than accepting it.
    module AnalysisWindows
      # What each command asks for, and whether it can run without it.
      ASKS = {
        tools: { keys: %i[stage tool], required: [] },
        database: { keys: %i[proteome alleles patient_alleles database label], required: [] },
        methylome: { keys: %i[workflow], required: [] },
        spectra: { keys: %i[acquisition licensed database], required: [] },
        provenance: { keys: %i[images models database parameters_file reference basecaller],
                      required: [] }
      }.freeze

      # Where leaving a field empty would otherwise answer for the user.
      DEFAULTS = { spectra: { acquisition: "dda" }, methylome: { workflow: "methylation" } }.freeze

      module_function

      # Whether this module runs a command.
      def runs?(id) = ASKS.key?(id.to_sym)

      # What the window says is running while a command runs.
      def label(id)
        { tools: "Analysis programs", database: "Search database",
          methylome: "Epigenetics workflow", spectra: "Proteomics route",
          provenance: "What the run records" }.fetch(id.to_sym, id.to_s.capitalize)
      end

      # Reading a whole reference proteome is the work here worth showing
      # progress for.
      def long?(id, _document) = id.to_sym == :database

      # The form a command's window shows, prefilled from what is open.
      def form(id, document)
        asks = ASKS.fetch(id.to_sym)
        form = Form.new(id.to_sym, asks[:keys], required: asks[:required])
        asks[:keys].each do |key|
          value = document[key] || DEFAULTS.dig(id.to_sym, key)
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

      # +tools+: every program with the licence that decides whether a workflow
      # may name it.
      def run_tools(_document, values)
        tools = Analysis::Tools
        entries = if !values[:tool].to_s.empty? then [tools[values[:tool]]]
                  elsif !values[:stage].to_s.empty? then tools.stage(values[:stage])
                  else tools.all
                  end
        rows = entries.map do |tool|
          [tool.label, tool.stage.to_s, tool.licence,
           tool.open? ? "may be named" : "your own licence", tool.what]
        end
        Result.table("#{entries.length} program(s), #{entries.count(&:open?)} that a workflow " \
                     "may name without your own licence",
                     %w[PROGRAM STAGE LICENCE IN_A_WORKFLOW WHAT_IT_DOES], rows,
                     notes: tools_notes(entries))
      end

      # The notes, which carry the licence position for the restricted ones.
      def tools_notes(entries)
        notes = [Analysis::Tools::NOTHING_IS_BUNDLED]
        licensed = entries.reject(&:open?)
        notes << Analysis::Tools::THE_PROBLEM_IS_HANDED_ON unless licensed.empty?
        notes + licensed.map { |tool| "#{tool.label}: #{tool.licence}. #{tool.note}" }
      end

      # +database+: the search database, written or summarised.
      def run_database(_document, values)
        builder = Analysis::VariantFasta
        entries = builder.build(reference: fasta_entries(values[:proteome]),
                                alleles: variant_entries(values[:alleles]),
                                patient: variant_entries(values[:patient_alleles]),
                                label: values[:label].to_s.empty? ? nil : values[:label])
        answer = if values[:database].to_s.empty?
                   builder.summary(entries)
                 else
                   builder.write(entries, values[:database])
                 end
        rows = entries.reject { |entry| entry.provenance == :reference }
                      .map do |entry|
          [entry.identifier, entry.provenance.to_s,
           entry.residues.to_s, entry.description]
        end
        Result.table(database_title(answer), %w[IDENTIFIER PROVENANCE RESIDUES DESCRIPTION],
                     rows, notes: answer[:notes] + [database_record_line(answer)])
      end

      # The title says what the database holds and what it is for.
      def database_title(answer)
        variants = answer[:provenance].except(:reference).values.sum
        "#{answer[:entries]} sequence(s), #{variants} of them searchable nowhere else: " \
          "without these the peptides spanning the edit come back as nothing found"
      end

      # The line the record has to carry.
      def database_record_line(answer)
        "Record this database with the result: sha256 #{answer[:sha256]}" \
          "#{", written to #{answer[:path]}" if answer[:path]}."
      end

      # +methylome+: one workflow, with the decisions that change its answer.
      def run_methylome(_document, values)
        name = values[:workflow].to_s.empty? ? "methylation" : values[:workflow]
        answer = Analysis::Epigenetics.workflow(name)
        rows = answer[:decisions].map { |line| ["decision", line] } +
               answer[:needs].map { |line| ["still needed", line] }
        Result.table("#{answer[:label]}: #{answer[:answers]}", %w[KIND WHAT], rows,
                     notes: answer[:notes] +
                            ["Programs: #{answer[:tools].map { |tool| tool[:label] }.join(", ")}."])
      end

      # +spectra+: the route for an acquisition mode, with the licensed
      # programs kept off it unless the user has said otherwise.
      def run_spectra(_document, values)
        answer = Analysis::Proteomics.plan(
          mode: values[:acquisition] || "dda", licensed: Array(values[:licensed]),
          database: values[:database]
        )
        rows = answer[:search].map { |tool| ["search", tool[:label], tool[:licence]] } +
               answer[:quantification].map { |tool| ["quantify", tool[:label], tool[:licence]] } +
               answer[:fdr].map { |level, meaning| ["false discovery", level.to_s, meaning] }
        Result.table("#{answer[:label]}: #{answer[:settles]}", %w[STAGE WHAT NOTE], rows,
                     notes: answer[:notes] + ["It cannot #{answer[:cannot]}"])
      end

      # +provenance+: what the record holds, and what it is missing.
      def run_provenance(_document, values)
        answer = Analysis::Provenance.check(
          images: values[:images] || {}, tool_versions: values[:models],
          database: values[:database], parameters: values[:parameters_file],
          reference: values[:reference], command: values[:basecaller]
        )
        rows = answer[:recorded].map { |key| [key.to_s, "recorded", ""] } +
               answer[:missing].map { |key, why| [key.to_s, "missing", why] } +
               answer[:unpinned].map do |tool|
                 [tool.to_s, "not pinned", "an image named by " \
                                           "tag can move"]
               end
        Result.table(provenance_title(answer), %w[ITEM STATE WHY_IT_MATTERS], rows,
                     notes: answer[:notes])
      end

      # The title says whether the run could be repeated from this record.
      def provenance_title(answer)
        return "The record is complete" if answer[:complete]

        "The record is incomplete: #{answer[:missing].length} item(s) missing" \
          "#{", #{answer[:unpinned].length} image(s) not pinned" unless answer[:unpinned].empty?}"
      end

      # The records of a FASTA the user downloaded.
      def fasta_entries(path)
        records(path).map do |header, sequence|
          identifier, description = header.split(" ", 2)
          { identifier: identifier, description: description.to_s, sequence: sequence }
        end
      end

      # The records of a variant file, which may hold residues or bases.
      def variant_entries(path)
        records(path).map do |header, sequence|
          key = sequence.match?(/\A[ACGTUN]+\z/i) ? :cds : :residues
          { :name => header.split(" ", 2).first, key => sequence }
        end
      end

      # The records of a FASTA file, as header and sequence pairs.
      def records(path)
        return [] if path.to_s.empty?

        text = File.read(path)
        raise ValidationError, "#{path} holds no FASTA record" unless text.include?(">")

        text.split(">").reject { |block| block.strip.empty? }.map do |block|
          header, *lines = block.lines
          [header.strip, lines.join.gsub(/\s+/, "")]
        end
      end
    end
  end
end
