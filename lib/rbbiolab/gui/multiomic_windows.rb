# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require_relative "form"
require_relative "result"

module RbBioLab
  module Gui
    # The windows of the multi-omic validation module, added in v2.9.0: the
    # assay catalogue, the long-read phasing plan, the peptide coverage of the
    # edited region, and what a bulk mean hides.
    #
    # What these windows hold to:
    #
    # * **Every assay is shown with what it cannot settle**, in a column of its
    #   own rather than in a footnote. A plan assembled from the assays that
    #   were easiest to get working answers the questions those assays happen
    #   to ask, and the window's job is to make the gap visible before the
    #   experiment rather than after it.
    # * **Short reads cannot phase an edit with its methylation**, and the
    #   phasing window says so instead of listing a short-read assay as an
    #   alternative. The two facts are on one molecule, and short reads do not
    #   keep molecules together.
    # * **A peptide list is a property of the protease, not of the protein.**
    #   Where no usable peptide covers the edited region the window says the
    #   assay would report the edited and the unedited protein identically, and
    #   offers the proteases that would see it.
    # * **A population mean is not a statement about any cell.** The mosaic
    #   window shows the distributions the measured mean is consistent with
    #   rather than one of them.
    # * Nothing here runs an instrument or sends a sample anywhere: these are
    #   plans for someone else to carry out, as the pipeline writer has been
    #   since v0.9.
    module MultiomicWindows
      # What each command asks for, and whether it can run without it.
      ASKS = {
        assays: { keys: %i[family assays aim], required: [] },
        phasing: { keys: %i[locus platform span subclone], required: %i[locus] },
        peptides: { keys: %i[residues region protease missed proteome],
                    required: %i[residues region] },
        mosaic: { keys: %i[mean readout maximum], required: %i[mean] },
        modified: { keys: %i[alignment call_threshold], required: %i[alignment] }
      }.freeze

      # Where leaving a field empty would otherwise answer for the user.
      DEFAULTS = { phasing: { platform: "nanopore" },
                   peptides: { protease: "trypsin" },
                   mosaic: { readout: "expression" } }.freeze

      module_function

      # Whether this module runs a command.
      def runs?(id) = ASKS.key?(id.to_sym)

      # What the window says is running while a command runs.
      def label(id)
        { assays: "Validation assays", phasing: "Phase the edit with its methylation",
          peptides: "Peptide coverage of the edit",
          mosaic: "What the mean hides",
          modified: "Modified bases from the reads" }.fetch(id.to_sym, id.to_s.capitalize)
      end

      # Digesting a protein and reading a proteome is the work here worth
      # showing progress for.
      def long?(id, _document) = id.to_sym == :peptides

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

      # +assays+: the catalogue, or a plan built from several of them.
      def run_assays(_document, values)
        return assay_plan(values) unless Array(values[:assays]).empty?

        entries = if values[:family].to_s.empty?
                    Validation::Catalogue.all
                  else
                    Validation::Catalogue.family(values[:family])
                  end
        rows = entries.map do |assay|
          [assay.name.to_s, assay.label, assay.family.to_s, assay.material, assay.settles,
           assay.cannot]
        end
        Result.table("#{entries.length} assay(s)",
                     %w[NAME ASSAY FAMILY MATERIAL SETTLES CANNOT_SETTLE], rows,
                     notes: [Validation::Catalogue::SILENCE_IS_NOT_AN_ANSWER])
      end

      # A plan of several assays, with what is left over after all of them.
      def assay_plan(values)
        aim = values[:aim].to_s.empty? ? "the question this plan is for" : values[:aim]
        answer = Validation::Catalogue.plan(aim, assays: Array(values[:assays]))
        rows = answer[:assays].map do |assay|
          [assay[:label], assay[:settles], assay[:cannot]]
        end
        Result.table("#{answer[:question]}: #{rows.length} assay(s), and what each leaves open",
                     %w[ASSAY SETTLES LEAVES_OPEN], rows, notes: answer[:notes])
      end

      # +phasing+: the long-read run, with the short-read sentence in the title
      # so it cannot be scrolled past.
      def run_phasing(_document, values)
        plan = Validation::LongRead.plan(
          locus: values[:locus], platform: values[:platform] || :nanopore,
          span: values[:span] || 20_000, subclone: values[:subclone]
        )
        rows = plan.steps.each_with_index.map { |step, index| [(index + 1).to_s, step] }
        Result.table(phasing_title(plan), %w[STEP WHAT_TO_DO], rows,
                     notes: [coverage_line(plan)] + plan.warnings +
                            plan.claims.map { |claim| claim[:statement] })
      end

      # +modified+: the modified bases a basecaller wrote into the reads,
      # read back as calls on the reference.
      def run_modified(_document, values)
        report = Validation::ModifiedBases.read(
          values[:alignment].to_s,
          threshold: (values[:call_threshold] || Validation::ModifiedBases::THRESHOLD).to_f
        )
        rows = report.calls.map do |call|
          [call.read, "#{call.reference}:#{call.position}", call.strand.to_s,
           call.probability, call.call.to_s, call.modification]
        end
        Result.table(modified_title(report),
                     %w[READ POSITION STRAND PROBABILITY CALL MODIFICATION], rows,
                     notes: modified_lines(report) + report.notes + report.limits)
      end

      # The title counts the calls that came out either way, because a no call
      # is the result this window exists to keep visible.
      def modified_title(report)
        "#{report.counted(:modified)} modified, #{report.counted(:unmodified)} unmodified, " \
          "#{report.counted(:no_call)} no call, from #{report.reads} read(s)"
      end

      # The reads as the methylation map would draw them.
      def modified_lines(report)
        pattern = Validation::ModifiedBases.pattern(report)
        return ["No read carried a call at any position."] if pattern[:positions].empty?

        ["Positions  #{pattern[:positions].join(", ")}"] +
          pattern[:reads].map { |read| "Read       #{read}" }
      end

      # The title states the one thing this run is for.
      def phasing_title(plan)
        "#{plan.locus} on #{plan.platform}: sequence and methylation from the same molecule, " \
          "which short reads cannot give"
      end

      # The coverage, written out with what the number is for.
      def coverage_line(plan)
        "Coverage: #{plan.coverage[:per_locus]}x at the locus, " \
          "#{plan.coverage[:per_allele]}x per allele. #{plan.coverage[:note]}"
      end

      # +peptides+: whether the assay can see the edited region at all.
      def run_peptides(_document, values)
        answer = Validation::Proteotypic.cover(
          sequence_of(values[:residues]), region: residues_of(values[:region]),
                                          protease: values[:protease] || :trypsin,
                                          missed: values[:missed] || 1,
                                          proteome: proteome_of(values[:proteome])
        )
        Result.table(peptide_title(answer), %w[PEPTIDE AT RESIDUES USABLE UNIQUE CAUTION],
                     peptide_rows(answer), notes: peptide_notes(answer))
      end

      # The title says plainly whether the assay would see the edit.
      def peptide_title(answer)
        if answer[:usable].empty?
          return "No usable peptide covers residues #{answer[:region]} after " \
                 "#{answer[:protease]} digestion: this assay would report the edited and the " \
                 "unedited protein identically"
        end

        "#{answer[:usable].length} usable peptide(s) cover residues #{answer[:region]} after " \
          "#{answer[:protease]} digestion"
      end

      # The peptides that cover the region.
      def peptide_rows(answer)
        answer[:covering].map do |peptide|
          unique = answer[:unique] && answer[:unique][peptide[:sequence]]
          [peptide[:sequence], "#{peptide[:start]}-#{peptide[:stop]}",
           peptide[:residues].to_s, peptide[:usable] ? "yes" : "no",
           unique_text(unique), peptide[:caution].to_s]
        end
      end

      # Whether a peptide was found in only one protein of the proteome given.
      def unique_text(unique)
        case unique
        when nil then "not checked"
        when true then "yes"
        else "shared"
        end
      end

      # The notes, with the alternatives where the digest sees nothing.
      def peptide_notes(answer)
        answer[:notes] + answer[:alternatives].map do |other|
          "#{other[:protease]} would give #{other[:usable]} usable peptide(s) here — " \
            "#{other[:note]}"
        end
      end

      # +mosaic+: the distributions one mean is consistent with.
      def run_mosaic(_document, values)
        answer = Validation::Mosaic.assess(values[:mean], readout: values[:readout] ||
                                                                   "expression",
                                                          maximum: values[:maximum] || 1.0)
        rows = answer[:readings].map do |reading|
          [reading[:description], "#{(reading[:fraction] * 100).round(1)} %",
           reading[:per_cell].to_s, reading[:meaning]]
        end
        Result.table("A bulk #{answer[:readout]} of #{answer[:mean]} is consistent with " \
                     "#{rows.length} different distributions",
                     %w[DISTRIBUTION CELLS PER_CELL WHAT_IT_WOULD_MEAN], rows,
                     notes: answer[:notes] + answer[:settled_by])
      end

      # The residues a +FIRST-LAST+ field names.
      def residues_of(text)
        first, last = text.to_s.split("-", 2)
        raise ValidationError, "the edited region is written FIRST-LAST, e.g. 140-160" if
          last.nil?

        Range.new(Integer(first.strip, 10), Integer(last.strip, 10))
      rescue ArgumentError
        raise ValidationError, "the edited region takes whole numbers, as in 140-160"
      end

      # The proteome the uniqueness check reads, where the user gave one.
      def proteome_of(path)
        return nil if path.to_s.empty?

        Immunogenicity::Neoantigens.read_proteome(path)
      end

      # A sequence from the user's own file.
      def sequence_of(path)
        File.read(path).lines.reject { |line| line.start_with?(">") }.join.gsub(/\s+/, "")
      end
    end
  end
end
