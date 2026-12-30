# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require_relative "form"
require_relative "result"

module RbBioLab
  module Gui
    # The windows of the Crops group, added in v3.4.0: the crop reference
    # genomes, one spacer across the copies of a gene in a polyploid, a deletion
    # between two cuts, and the named elements of a promoter.
    #
    # What these windows hold to:
    #
    # * **A copy that was not opened is not a copy that does not exist.** The
    #   homoeolog window answers for the files it was given and says so on
    #   screen, because "three of three" across two files is a wrong answer
    #   dressed as a complete one.
    # * **A deletion size is geometry.** The window prints what two cuts and a
    #   clean join would leave, lists the inversion and the chewed-back ends
    #   beside it, and gives no rate.
    # * **A broken element is not a knocked-out gene.** The promoter window
    #   says the gene is intact and that whether the promoter still fires is a
    #   measurement in the plant.
    # * **A genome that is not here is named.** The plantain's B genome is in no
    #   Ensembl Plants assembly, and the genome window prints that rather than
    #   letting a scan against the A genome stand in for it.
    # * **No field in these windows reaches a person.** These are plant loci;
    #   the safety gate is untouched and nothing here asks for a cell type.
    module CropWindows
      # What each command asks for, and whether it can run without it.
      ASKS = {
        crop_genomes: { keys: [], required: [] },
        homoeologs: { keys: %i[spacer gene_copies nuclease max_mismatches],
                      required: %i[spacer gene_copies] },
        excise: { keys: %i[left_spacer right_spacer deletion start stop nuclease top],
                  required: [] },
        binding_elements: { keys: %i[elements start_site nuclease], required: %i[elements] }
      }.freeze

      # Where leaving a field empty would otherwise answer for the user.
      DEFAULTS = { homoeologs: { nuclease: "SpCas9", max_mismatches: 5 },
                   excise: { nuclease: "SpCas9", deletion: "20-100", top: 10 },
                   binding_elements: { nuclease: "SpCas9" } }.freeze

      module_function

      # Whether this module runs a command.
      def runs?(id) = ASKS.key?(id.to_sym)

      # What the window says is running while a command runs.
      def label(id)
        { crop_genomes: "Crop reference genomes",
          homoeologs: "One spacer across the copies",
          excise: "A deletion between two cuts",
          binding_elements: "Named elements in the promoter" }.fetch(id.to_sym, id.to_s.capitalize)
      end

      # None of this work is long: the sequences are a locus each, and the
      # scans are a sliding window over a few kilobases.
      def long?(_id, _document) = false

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

      # The sequence these commands work on, or the sentence that says how to
      # open one.
      def sequence(document)
        document.sequence ||
          raise(Error, "open the locus first: Home ▸ Open FASTA, or Open GenBank")
      end

      # +crop_genomes+: the reference genomes, with the ploidy that decides how
      # many copies a design has to reach, and what is missing from each.
      def run_crop_genomes(_document, values)
        genomes = values[:crop] ? [Crop::Genomes[values[:crop]]] : Crop::Genomes.all
        rows = genomes.map do |genome|
          [genome.crop, genome.assembly, genome.formula, genome.copies.to_s,
           genome.chromosomes&.to_s || "not stated",
           genome.incomplete? ? "missing: #{genome.missing.first}" : "complete for this work"]
        end
        notes = genomes.flat_map do |genome|
          genome.missing.map { |name| "#{genome.crop}: NOT HERE — #{name}" } +
            genome.notes.map { |note| "#{genome.crop}: #{note}" }
        end
        Result.table("#{rows.length} crop reference genome#{"s" unless rows.length == 1}",
                     %w[CROP ASSEMBLY GENOME COPIES CHROMOSOMES SEQUENCE], rows,
                     notes: notes + genomes.map { |genome| "#{genome.crop}: #{genome.provider}" })
      end

      # +homoeologs+: one spacer against each copy, and the copies it misses.
      def run_homoeologs(document, values)
        copies = open_copies(document, values[:gene_copies])
        report = Crop::Homoeologs.compare(values[:spacer], copies: copies,
                                                           nuclease: values[:nuclease] || "SpCas9",
                                                           max_mismatches: values[:max_mismatches] || 5)
        rows = report.matches.map do |match|
          [match.copy, match.verdict.to_s, match.mismatches&.to_s || "—",
           match.position&.to_s || "—", match.strand&.to_s || "—", match.pam || "—"]
        end
        Result.table(homoeolog_title(report), %w[COPY VERDICT MM POSITION STRAND PAM], rows,
                     notes: report.matches.map(&:sentence) + report.notes)
      end

      # The title says plainly whether the spacer reaches every copy.
      def homoeolog_title(report)
        return "#{report.summary} — every copy given is cut" if report.complete?

        "#{report.summary} — misses #{report.missed.map(&:copy).join(", ")}"
      end

      # The copies, read from the files the form names. A file that is not
      # there is said by name, because a comparison that silently drops a copy
      # answers for a genome the user does not have.
      def open_copies(document, copies)
        entries = copies.is_a?(Hash) ? copies : {}
        raise Error, "name the copies as label=path, one per copy of the gene" if entries.empty?

        entries.to_h do |label, path|
          sequence = if path.to_s.empty?
                       sequence(document)
                     else
                       IO::Fasta.read(path).first ||
                         raise(Error, "#{path} holds no sequence for copy #{label}")
                     end
          [label.to_s, sequence]
        end
      rescue Errno::ENOENT => e
        raise Error, "cannot open a copy: #{e.message}"
      end

      # +excise+: the deletion two cuts would leave, and what else they do.
      def run_excise(document, values)
        locus = sequence(document)
        return excision_plan(locus, values) if values[:left_spacer] && values[:right_spacer]

        pairs = Crop::Excision.pairs(locus, nuclease: values[:nuclease] || "SpCas9",
                                            between: deletion_range(values[:deletion]),
                                            within: region(values))
        rows = pairs.first(values[:top] || 10).map do |pair|
          [pair[:deleted].to_s, pair[:left].spacer, pair[:left].strand.to_s,
           pair[:right].spacer, pair[:right].strand.to_s,
           (pair[:deleted] % 3).zero? ? "in frame" : "frameshift"]
        end
        Result.table("#{pairs.length} pair(s) of guides #{values[:deletion] || "20-100"} bases apart",
                     %w[BP LEFT L-STRAND RIGHT R-STRAND FRAME], rows,
                     notes: ["A pair here is a geometry, not a plan: pick one and run it again " \
                             "with both spacers to see the junction and what else the pair does."] +
                            Crop::Excision::STANDING_NOTES)
      end

      # The plan for a chosen pair.
      def excision_plan(locus, values)
        guides = Design::GuideFinder.new.candidates(locus,
                                                    nuclease: values[:nuclease] || "SpCas9")
        left = find_guide(guides, values[:left_spacer])
        right = find_guide(guides, values[:right_spacer])
        plan = Crop::Excision.plan(left, right, sequence: locus)
        Result.report(plan.summary,
                      ["Cuts: #{plan.left_cut} and #{plan.right_cut}",
                       "Protospacers #{plan.spacing} bp apart, " \
                       "#{plan.opposite_strands? ? "on opposite strands" : "on the same strand"}",
                       "Junction after a clean join: #{plan.junction}",
                       "Fragment lost: #{plan.fragment.length} bp",
                       "", "The same pair of cuts also gives:", *plan.outcomes],
                      notes: plan.notes)
      end

      # The guide whose spacer the form names, or the sentence that says it is
      # not a site in this sequence.
      def find_guide(guides, spacer)
        wanted = spacer.to_s.upcase
        guides.find { |guide| guide.spacer.to_s.upcase == wanted } ||
          raise(Error, "#{wanted} is not a site with this nuclease's PAM in the open sequence")
      end

      # The region both cuts must fall in, read from the 1-based positions the
      # rest of the application uses, or nil when the whole sequence is open to
      # the search.
      def region(values)
        return nil if values[:start].nil? && values[:stop].nil?

        from = (values[:start] || 1).to_i - 1
        to = (values[:stop] || values[:start]).to_i - 1
        raise Error, "the region ends before it starts: #{from + 1}-#{to + 1}" if to < from

        from..to
      end

      # The deletion sizes a search looks for.
      def deletion_range(text)
        return 20..100 if text.to_s.empty?

        from, to = text.to_s.split("-", 2).map { |part| Integer(part, exception: false) }
        raise Error, "write the deletion sizes as FROM-TO in bases, e.g. 40-60" if from.nil? || to.nil?

        from..to
      end

      # +binding_elements+: where each published element is, and which guides
      # cut inside one.
      def run_binding_elements(document, values)
        locus = sequence(document)
        elements = named_elements(values[:elements])
        report = Crop::Elements.locate(elements, locus,
                                       start_site: values[:start_site] && (values[:start_site] - 1))
        guides = Design::GuideFinder.new.candidates(locus, nuclease: values[:nuclease] || "SpCas9")
        cutting = Crop::Elements.overlaps(guides, report).select(&:breaks_element?)
        rows = cutting.map do |overlap|
          [overlap.guide.spacer, overlap.guide.pam, overlap.guide.strand.to_s,
           overlap.guide.cut_site.to_s,
           overlap.cut_inside.map { |hit| hit.element.name }.join(", ")]
        end
        Result.table(elements_title(report, cutting), %w[SPACER PAM STRAND CUT ELEMENT], rows,
                     notes: report.found.map(&:sentence) +
                            report.absent.map { |e| "#{e.name}: not in the open sequence" } +
                            report.notes)
      end

      # The title names both halves of the answer: what was found, and what
      # would cut it.
      def elements_title(report, cutting)
        "#{report.summary}; #{cutting.length} guide(s) cut inside an element"
      end

      # The elements the form names, as name=sequence pairs.
      def named_elements(elements)
        entries = elements.is_a?(Hash) ? elements : {}
        raise Error, "name the elements as name=sequence, from the paper that published them" if
          entries.empty?

        entries.map do |name, sequence|
          Crop::Elements::Element.new(name: name.to_s, sequence: sequence.to_s)
        end
      end
    end
  end
end
