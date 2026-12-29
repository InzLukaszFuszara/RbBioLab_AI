# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require_relative "form"
require_relative "result"

module RbBioLab
  module Gui
    # The windows of the Epigenome tab, added in v2.1.0: the biosamples an
    # answer can be about, the histone marks over a region, accessibility,
    # methylation with its coverage, the CpG islands of the open sequence, the
    # contact domains and CTCF sites around a locus, the candidate regulatory
    # elements and their links, the repeat families, and a methylation clock's
    # output.
    #
    # What these windows hold to:
    #
    # * **The cell type is asked for, not assumed.** Every window that reads a
    #   measurement has the cell type as a required field, and the domain layer
    #   refuses a missing one by name. There is no default, because a default
    #   would be indistinguishable from an answer.
    # * **A track measured in another biosample is refused**, not averaged in.
    # * **Every claim shows its evidence level**, so a model's output and a
    #   replicated measurement are not printed as if they were the same thing.
    # * **A methylation clock is reported as a clock's output.** No window of
    #   this application calls it a biological age, a prognosis or a health
    #   claim, and none of them turns it into advice for a person.
    # * **An imprinting control region is flagged wherever one is touched.**
    #   Imprinting is a reason the germline refusal exists; the gate is not
    #   relaxed here, and nothing in these windows designs a germline edit.
    # * **No chromatin data ships with the application.** Each window reads a
    #   file the user fetched under the source's own licence.
    module EpigenomeWindows
      # What each command asks for, and whether it can run without it.
      ASKS = {
        biosamples: { keys: [], required: [] },
        chromatin: { keys: %i[track tracks assay track_cell_type chromosome start stop cell_type],
                     required: %i[chromosome start stop cell_type] },
        accessibility: { keys: %i[track assay track_cell_type chromosome start stop cell_type],
                         required: %i[track chromosome start stop cell_type] },
        methylation: { keys: %i[track assay coverage_column compare compare_cell_type
                                minimum_difference chromosome start stop cell_type],
                       required: %i[track chromosome start stop cell_type] },
        cpg_islands: { keys: %i[fasta genbank chromosome start], required: [] },
        architecture: { keys: %i[domains ctcf loops chromosome from_position to_position cell_type],
                        required: %i[domains chromosome from_position to_position cell_type] },
        elements: { keys: %i[track links link_method element chromosome start stop cell_type],
                    required: %i[track chromosome start stop cell_type] },
        repeats: { keys: %i[track chromosome start stop cell_type],
                   required: %i[track chromosome start stop cell_type] },
        clock: { keys: %i[clock clock_value], required: %i[clock clock_value] }
      }.freeze

      module_function

      # Whether this module runs a command.
      def runs?(id) = ASKS.key?(id.to_sym)

      # What the window says is running while a command runs.
      def label(id)
        { biosamples: "Biosamples", chromatin: "Chromatin state",
          accessibility: "Accessibility", methylation: "Methylation",
          cpg_islands: "CpG islands", architecture: "Genome architecture",
          elements: "Regulatory elements", repeats: "Repeats",
          clock: "Methylation clock" }.fetch(id.to_sym, id.to_s.capitalize)
      end

      # A track can be large, so reading one is work the window shows progress
      # for. Nothing here goes to the network.
      def long?(id, _document) = %i[chromatin accessibility methylation elements repeats].include?(id.to_sym)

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

      # Carries out a command with what the form holds.
      def run(id, document, values, _token = nil)
        send("run_#{id}", document, values)
      rescue SafetyRefusal => e
        Result.refusal("Refused: #{label(id)}", e.reasons)
      end

      # The region the form describes, as 0-based half-open bounds. The window
      # asks in the 1-based inclusive form a person reads.
      def region(values)
        chromosome = values[:chromosome] or raise Error, "give the chromosome"
        start = values[:start] or raise Error, "give the first base"
        stop = values[:stop] or raise Error, "give the last base"
        raise ValidationError, "the last base must not be before the first" if stop < start

        [chromosome, start - 1, stop]
      end

      # The biosample the form names, refused when it is empty.
      def cell_type(values)
        Epigenome::CellType.require!(values[:cell_type])
      end

      # The biosample a track was measured in. It defaults to the one being
      # asked about, because that is the common case; where the user says the
      # file came from other cells, the domain layer refuses the query instead
      # of answering from the wrong epigenome.
      def track_cell_type(values)
        Epigenome::CellType.require!(values[:track_cell_type] || values[:cell_type])
      end

      # The notes a claim list becomes, each with its evidence level.
      def claim_notes(claims) = claims.map(&:to_s)

      # +biosamples+: the cell types an epigenetic answer can be about, with
      # what each one does and does not stand in for.
      def run_biosamples(_document, _values)
        rows = Epigenome::CellType.all.map do |cell|
          [cell.name, cell.label, cell.kind, cell.ontology, cell.lineage]
        end
        Result.table("#{rows.length} biosample(s) this version reads data for",
                     %w[NAME LABEL KIND ONTOLOGY LINEAGE], rows,
                     notes: Epigenome::CellType.all.map { |cell| "#{cell.label}: #{cell.caveat}" } +
                            [Epigenome::NO_CELL_TYPE])
      end

      # +chromatin+: what the histone marks over a region say in one cell type.
      def run_chromatin(_document, values)
        chromosome, start, stop = region(values)
        cell = cell_type(values)
        reading = Epigenome::Marks.read(mark_tracks(values, track_cell_type(values)),
                                        chromosome: chromosome,
                                        start: start, stop: stop, cell_type: cell)
        Result.report("Chromatin state — #{reading.locus} in #{cell.label}",
                      ["state: #{reading.state}"] +
                      reading.marks.map do |assay, hits|
                        "#{Epigenome::Marks.label_for(assay)}: #{hits} interval(s)"
                      end,
                      notes: claim_notes(reading.claims))
      end

      # The mark tracks the form names: either one track with its assay, or
      # several as NAME=PATH, which is how a window compares marks.
      def mark_tracks(values, cell)
        entries = Array(values[:tracks]).map { |entry| entry.to_s.split("=", 2) }
        entries = [[values[:assay], values[:track]]] if entries.empty?
        entries.map do |assay, path|
          raise Error, "give a track file and the assay it holds" if path.nil? || assay.nil?

          Epigenome::Track.read_bed(path, cell_type: cell, assay: assay,
                                          source: File.basename(path), evidence: :replicated)
        end
      end

      # +access+: whether the region is accessible in these cells.
      def run_accessibility(_document, values)
        chromosome, start, stop = region(values)
        cell = cell_type(values)
        track = peaks(values[:track], values[:assay] || "atac", track_cell_type(values))
        finding = Epigenome::Accessibility.at(track, chromosome: chromosome, start: start,
                                                     stop: stop, cell_type: cell)
        Result.report("Accessibility — #{finding.locus} in #{cell.label}", finding.lines.first(5),
                      notes: claim_notes(finding.claims) + [track.provenance])
      end

      # A peak file, read as narrowPeak when it has ten columns so that the
      # summit offset survives, and as BED otherwise.
      def peaks(path, assay, cell)
        raise Error, "give a peak file" if path.nil?

        first = File.foreach(path).find { |line| !line.start_with?("#", "track", "browser") }
        reader = first.to_s.split(/\t|\s+/).length >= 10 ? :read_narrow_peak : :read_bed
        Epigenome::Track.public_send(reader, path, cell_type: cell, assay: assay,
                                                   source: File.basename(path), evidence: :replicated)
      end

      # +methylation+: the methylation of the region with its coverage, the
      # imprinting control regions it touches, and where a second sample
      # differs from it.
      def run_methylation(_document, values)
        chromosome, start, stop = region(values)
        cell = cell_type(values)
        track = methylation_track(values, values[:track], cell)
        level = Epigenome::Methylation.level(track, chromosome: chromosome, start: start,
                                                    stop: stop, cell_type: cell)
        differences = differences(values, track)
        Result.report("Methylation — #{level.locus} in #{cell.label}",
                      level.lines + differences.map { |region| "different: #{region}" },
                      notes: claim_notes(level.claims) + [track.provenance])
      end

      # One per-CpG track, with the coverage column where the file has one.
      def methylation_track(values, path, cell)
        raise Error, "give a per-CpG methylation file" if path.nil?

        Epigenome::Methylation.read(path, cell_type: cell, assay: (values[:assay] || "wgbs").to_sym,
                                          coverage_column: values[:coverage_column])
      end

      # The differentially methylated regions, where the form named a second
      # track. The second biosample is asked for separately, because comparing
      # two cell types and comparing two samples of one are different claims.
      def differences(values, track)
        return [] unless values[:compare]

        other = methylation_track(values, values[:compare],
                                  Epigenome::CellType.require!(values[:compare_cell_type] ||
                                                               values[:cell_type]))
        Epigenome::Methylation.differences(track, other,
                                           minimum: values[:minimum_difference] || 0.2)
      end

      # +cpg+: the CpG islands of the open sequence, with their shores.
      def run_cpg_islands(document, values)
        sequence = document.sequence || load_sequence(values)
        raise Error, "open a sequence first, or give a FASTA file" if sequence.nil?

        islands = Epigenome::Methylation.islands(sequence,
                                                 chromosome: values[:chromosome] || sequence.id || "seq",
                                                 offset: (values[:start] || 1) - 1)
        rows = islands.map do |island|
          [island.locus, island.length, format("%.0f%%", island.gc * 100), format("%.2f", island.ratio)]
        end
        Result.table("#{islands.length} CpG island(s) by the Gardiner-Garden and Frommer criteria",
                     %w[LOCUS LENGTH GC CPG_OBS/EXP], rows,
                     notes: ["Over 200 bp, GC above 50%, observed CpG at least 0.6 of expected " \
                             "(Gardiner-Garden and Frommer 1987, J Mol Biol 196:261).",
                             "Shores reach #{Epigenome::Methylation::SHORE} bp either side and " \
                             "shelves the next #{Epigenome::Methylation::SHORE} bp; the " \
                             "tissue-specific differences sit in the shores."])
      end

      # The sequence a FASTA or GenBank field names, when nothing is open.
      def load_sequence(values)
        return IO::Genbank.read(values[:genbank]).sequence if values[:genbank]
        return IO::Fasta.read(values[:fasta]).first if values[:fasta]

        nil
      end

      # +architecture+: whether two positions share a contact domain, what lies
      # between them, and what the CTCF pairs do.
      def run_architecture(_document, values)
        cell = cell_type(values)
        chromosome = values[:chromosome] or raise Error, "give the chromosome"
        domains = Epigenome::Architecture.read_domains(values[:domains] ||
                                                       raise(Error, "give a domain file"),
                                                       cell_type: cell)
        relation = relate(values, domains, chromosome, cell)
        pairs = ctcf_pairs(values, cell)
        Result.report("Architecture — #{relation.from} to #{relation.to} in #{cell.label}",
                      relation.lines, notes: claim_notes(relation.claims + pairs))
      end

      # The relation between the two positions the form names.
      def relate(values, domains, chromosome, cell)
        from = values[:from_position] or raise Error, "give the first position"
        to = values[:to_position] or raise Error, "give the second position"
        loops = values[:loops] ? Epigenome::Architecture.read_loops(values[:loops], cell_type: cell) : []
        Epigenome::Architecture.relate(domains: domains, loops: loops,
                                       first: [chromosome, from - 1], second: [chromosome, to - 1],
                                       cell_type: cell)
      end

      # What the CTCF sites of a file say taken in order, two at a time.
      def ctcf_pairs(values, cell)
        return [] unless values[:ctcf]

        sites = Epigenome::Architecture.read_ctcf(values[:ctcf], cell_type: cell)
        sites.each_cons(2).map { |first, second| Epigenome::Architecture.pair(first, second) }
      end

      # +elements+: the candidate regulatory elements over a region and the
      # genes they are linked to, each link with the evidence of its method.
      def run_elements(_document, values)
        chromosome, start, stop = region(values)
        cell = cell_type(values)
        track = Epigenome::Regulatory.read_elements(values[:track] ||
                                                     raise(Error, "give a cCRE file"), cell_type: cell)
        claims = Epigenome::Regulatory.elements_at(track, chromosome: chromosome, start: start,
                                                          stop: stop, cell_type: cell)
        links = element_links(values, cell)
        rows = links.map do |link|
          [link.element, link.gene, link.method_declaration[:label], link.evidence.label, link.score]
        end
        Result.table("#{claims.length} element(s) and #{links.length} link(s) in #{cell.label}",
                     %w[ELEMENT GENE METHOD EVIDENCE SCORE], rows,
                     notes: claim_notes(claims) + link_notes(links))
      end

      # The links the form names, narrowed to one element when it names one.
      def element_links(values, cell)
        return [] unless values[:links]

        method_name = (values[:link_method] || "abc").to_sym
        links = Epigenome::Regulatory.read_links(values[:links], cell_type: cell,
                                                                 method_name: method_name)
        values[:element] ? Epigenome::Regulatory.targets_of(links, values[:element]) : links
      end

      # What each method behind a link can and cannot support, said once per
      # method rather than once per row.
      def link_notes(links)
        links.map(&:method_name).uniq.map do |method_name|
          declaration = Epigenome::Regulatory::LINK_METHODS.fetch(method_name)
          "#{declaration[:label]}: #{declaration[:says]}"
        end
      end

      # +repeats+: the repeat families over a region and what they mean for a
      # guide and for the validation that follows it.
      def run_repeats(_document, values)
        chromosome, start, stop = region(values)
        cell = cell_type(values)
        track = Epigenome::Repeats.read(values[:track] || raise(Error, "give a repeat annotation"),
                                        cell_type: cell)
        claims = Epigenome::Repeats.overlapping(track, chromosome: chromosome, start: start,
                                                       stop: stop, cell_type: cell)
        Result.report("Repeats — #{chromosome}:#{start + 1}-#{stop}",
                      claims.empty? ? ["no annotated repeat covers the region"] : claims.map(&:statement),
                      notes: claims.empty? ? [track.provenance] : claim_notes(claims))
      end

      # +clock+: a methylation clock's output, reported as the model's output.
      # The window prints what the clock is not, every time.
      def run_clock(_document, values)
        name = values[:clock] or raise Error, "give the clock"
        value = values[:clock_value] or raise Error, "give the number your own pipeline produced"
        reading = Epigenome::Clocks.report(name, value)
        Result.report("#{reading.declaration[:label]} — the model's output",
                      reading.lines.first(4), notes: claim_notes(reading.claims))
      end
    end
  end
end
