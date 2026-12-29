# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

module RbBioLab
  class CLI
    # The commands of the chromatin and epigenome reference layer, added in
    # v2.1.0: +biosamples+, +chromatin+, +access+, +methylation+, +cpg+,
    # +architecture+, +elements+, +repeats+ and +clock+.
    #
    # Every one of them reads a file the user fetched themselves, and every one
    # that reads a measurement refuses to run without +--cell-type+. The
    # refusal is the point: an epigenetic state is a property of a cell type,
    # and an answer from the wrong cells looks exactly like an answer from the
    # right ones.
    module Epigenome
      private

      # The region a command was asked about, as 0-based half-open bounds.
      # The command line speaks 1-based inclusive, as the rest of the
      # application's interface does.
      def region_from(options)
        chromosome = options[:chromosome] or raise Error, "give --chromosome"
        start = options[:start] or raise Error, "give --start"
        stop = options[:stop] or raise Error, "give --stop"
        raise ValidationError, "--stop must not be before --start" if stop < start

        [chromosome, start - 1, stop]
      end

      # The biosample the command was asked about, refused when missing.
      def cell_type_from(options)
        RbBioLab::Epigenome::CellType.require!(options[:cell_type] || options[:context])
      end

      # The biosample a track was measured in, which defaults to the one being
      # asked about. Where the two differ the domain layer refuses rather than
      # answering from the wrong epigenome.
      def track_cell_type_from(options)
        RbBioLab::Epigenome::CellType.require!(options[:track_cell_type] ||
                                               options[:cell_type] || options[:context])
      end

      # Prints a claim list the way every command in this module prints it.
      def print_claims(claims)
        claims.each { |claim| @out.puts("CLAIM       #{claim}") }
      end

      # The chromatin data the +guides+ command was given, as the hash
      # RbBioLab.design_guides takes, or nil when no track was named. Each track
      # is read for the biosample the user named: the designer refuses to rank
      # for chromatin without a cell type, because an answer read in the wrong
      # cells looks exactly like one read in the right cells.
      def chromatin_from(options)
        tracks = chromatin_tracks(options)
        return nil if tracks.empty?

        cell_type = options[:cell_type] || options[:context]
        raise Error, RbBioLab::Epigenome::NO_CELL_TYPE if cell_type.nil?

        tracks.merge(cell_type: cell_type, chromosome: options[:chromosome] || "seq",
                     offset: (options[:sequence_start] || 1) - 1)
      end

      # The tracks named by --accessibility, --nucleosome, --tracks and
      # --methylation-track, each read for the cell type the user named.
      def chromatin_tracks(options)
        cell_type = options[:cell_type] || options[:context]
        {
          accessibility: chromatin_track(options[:accessibility], :atac, cell_type),
          nucleosome: chromatin_track(options[:nucleosome], :nucleosome, cell_type),
          methylation: chromatin_track(options[:methylation_track], :wgbs, cell_type, graph: true),
          marks: mark_tracks_for(options, cell_type)
        }.reject { |_, value| value.nil? || value == [] }
      end

      # One track file, or nil when the flag was not given.
      def chromatin_track(path, assay, cell_type, graph: false)
        return nil if path.nil?
        raise Error, RbBioLab::Epigenome::NO_CELL_TYPE if cell_type.nil?

        reader = graph ? :read_bed_graph : :read_bed
        RbBioLab::Epigenome::Track.public_send(reader, path, cell_type: cell_type, assay: assay,
                                                             source: File.basename(path),
                                                             evidence: :replicated)
      end

      # The mark tracks named as NAME=PATH by --tracks.
      def mark_tracks_for(options, cell_type)
        Array(options[:tracks]).map do |entry|
          assay, path = entry.to_s.split("=", 2)
          raise Error, "--tracks takes NAME=PATH entries" if path.nil?

          chromatin_track(path, assay, cell_type)
        end
      end

      # What the chromatin reading says about the candidates it flagged, and what
      # the term is. The sequence score and the chromatin term are printed as two
      # columns and explained as two measurements, never averaged into one.
      def print_chromatin_notes(ranked)
        readings = ranked.filter_map { |entry| entry[:chromatin] }
        return if readings.empty?

        @out.puts
        @out.puts("chromatin read in #{readings.first.cell_type.label}")
        readings.select(&:flagged?).each do |reading|
          @out.puts("#{reading.guide.spacer}:")
          reading.flags.each { |flag| @out.puts("  flag: #{flag}") }
          reading.advice.each { |line| @out.puts("  try:  #{line}") }
        end
        readings.first.claims.each { |claim| @out.puts("NOTE          #{claim}") }
      end

      # +biosamples+: the cell types an epigenetic answer can be about.
      def command_biosamples(options)
        samples = RbBioLab::Epigenome::CellType.all
        return @out.puts(JSON.pretty_generate(samples.map { |cell| cell_hash(cell) })) if options[:json]

        samples.each do |cell|
          @out.puts("#{cell.name}  #{cell.provenance}")
          @out.puts("  lineage: #{cell.lineage}")
          @out.puts("  caveat:  #{cell.caveat}")
        end
        @out.puts("NOTE        #{RbBioLab::Epigenome::NO_CELL_TYPE}")
      end

      # One biosample as data.
      def cell_hash(cell)
        { name: cell.name, label: cell.label, kind: cell.kind, ontology: cell.ontology,
          lineage: cell.lineage, context: cell.context, caveat: cell.caveat }.compact
      end

      # +chromatin+: what the histone marks over a region say, in one cell type.
      def command_chromatin(options)
        chromosome, start, stop = region_from(options)
        reading = RbBioLab::Epigenome::Marks.read(
          mark_tracks(options), chromosome: chromosome, start: start, stop: stop,
                                cell_type: cell_type_from(options)
        )
        return @out.puts(JSON.pretty_generate(reading.to_h)) if options[:json]

        reading.lines.each { |line| @out.puts(line) }
      end

      # The mark tracks named by <tt>--tracks h3k27ac=path,h3k9me3=path</tt>,
      # or the single <tt>--track</tt> with its <tt>--assay</tt>.
      def mark_tracks(options)
        cell_type = track_cell_type_from(options)
        if options[:tracks]
          return Array(options[:tracks]).map do |entry|
            assay, path = entry.split("=", 2)
            raise Error, "--tracks takes NAME=PATH entries" if path.nil?

            RbBioLab::Epigenome::Track.read_bed(path, cell_type: cell_type, assay: assay,
                                                      source: File.basename(path), evidence: :replicated)
          end
        end

        path = options[:track] or raise Error, "give --track or --tracks"
        assay = options[:assay] or raise Error, "give --assay, e.g. h3k27ac"
        [RbBioLab::Epigenome::Track.read_bed(path, cell_type: cell_type, assay: assay,
                                                   source: File.basename(path), evidence: :replicated)]
      end

      # +access+: whether a region is accessible in one cell type.
      def command_access(options)
        chromosome, start, stop = region_from(options)
        path = options[:track] or raise Error, "give --track"
        assay = (options[:assay] || "atac").to_sym
        track = read_peaks(path, assay, track_cell_type_from(options))
        finding = RbBioLab::Epigenome::Accessibility.at(
          track, chromosome: chromosome, start: start, stop: stop,
                 cell_type: cell_type_from(options)
        )
        return @out.puts(JSON.pretty_generate(finding.to_h)) if options[:json]

        finding.lines.each { |line| @out.puts(line) }
      end

      # A peak file, read as narrowPeak where it has ten columns and as BED
      # otherwise, so the summit offset is kept when the file carries one.
      def read_peaks(path, assay, cell_type)
        columns = File.foreach(path).find { |line| !line.start_with?("#", "track", "browser") }
                      .to_s.split(/\t|\s+/).length
        reader = columns >= 10 ? :read_narrow_peak : :read_bed
        RbBioLab::Epigenome::Track.public_send(reader, path, cell_type: cell_type, assay: assay,
                                                             source: File.basename(path),
                                                             evidence: :replicated)
      end

      # +methylation+: the methylation of a region, with its coverage, and the
      # imprinting control regions it touches.
      def command_methylation(options)
        chromosome, start, stop = region_from(options)
        cell_type = cell_type_from(options)
        track = methylation_track(options, options[:track], cell_type)
        level = RbBioLab::Epigenome::Methylation.level(
          track, chromosome: chromosome, start: start, stop: stop, cell_type: cell_type
        )
        differences = methylation_differences(options, track)
        if options[:json]
          return @out.puts(JSON.pretty_generate(level.to_h.merge(differences: differences.map(&:to_h))))
        end

        level.lines.each { |line| @out.puts(line) }
        differences.each { |region| @out.puts("DIFFERENT   #{region}") }
      end

      # One methylation track, with the coverage column where the file has one.
      def methylation_track(options, path, cell_type)
        raise Error, "give --track with a per-CpG methylation file" if path.nil?

        RbBioLab::Epigenome::Methylation.read(path, cell_type: cell_type,
                                                    assay: (options[:assay] || "wgbs").to_sym,
                                                    coverage_column: options[:coverage_column])
      end

      # The differentially methylated regions, where a second track was given.
      def methylation_differences(options, track)
        return [] unless options[:compare]

        other = methylation_track(options, options[:compare],
                                  options[:compare_cell_type] || options[:cell_type])
        RbBioLab::Epigenome::Methylation.differences(
          track, other, minimum: options[:minimum_difference] || 0.2
        )
      end

      # +cpg+: the CpG islands of the open sequence, with shores and shelves.
      def command_cpg(options)
        sequence = sequence_from(options)
        islands = RbBioLab::Epigenome::Methylation.islands(
          sequence, chromosome: options[:chromosome] || sequence.id || "seq",
                    offset: (options[:start] || 1) - 1
        )
        return @out.puts(JSON.pretty_generate(islands.map(&:to_h))) if options[:json]

        @out.puts("islands:   #{islands.length}")
        islands.each { |island| @out.puts("ISLAND      #{island}") }
        @out.puts("NOTE        Shores reach #{RbBioLab::Epigenome::Methylation::SHORE} bp either " \
                  "side and shelves the next #{RbBioLab::Epigenome::Methylation::SHORE} bp; the " \
                  "tissue-specific differences sit in the shores.")
      end

      # +architecture+: whether two positions share a contact domain, and what
      # the CTCF sites between them do.
      def command_architecture(options)
        chromosome = options[:chromosome] or raise Error, "give --chromosome"
        cell_type = cell_type_from(options)
        domains = RbBioLab::Epigenome::Architecture.read_domains(
          options[:domains] || raise(Error, "give --domains"), cell_type: cell_type
        )
        relation = relate_positions(options, domains, chromosome, cell_type)
        pairs = ctcf_pairs(options, cell_type)
        return @out.puts(JSON.pretty_generate(relation.to_h.merge(ctcf: pairs.map(&:to_h)))) if options[:json]

        relation.lines.each { |line| @out.puts(line) }
        print_claims(pairs)
      end

      # The relation between the two positions a command was given.
      def relate_positions(options, domains, chromosome, cell_type)
        from = options[:from_position] or raise Error, "give --from-position"
        to = options[:to_position] or raise Error, "give --to-position"
        loops = if options[:loops]
                  RbBioLab::Epigenome::Architecture.read_loops(options[:loops],
                                                               cell_type: cell_type)
                else
                  []
                end
        RbBioLab::Epigenome::Architecture.relate(
          domains: domains, loops: loops, first: [chromosome, from - 1],
          second: [chromosome, to - 1], cell_type: cell_type
        )
      end

      # What the CTCF sites of a file say when taken in pairs, in order.
      def ctcf_pairs(options, cell_type)
        return [] unless options[:ctcf]

        sites = RbBioLab::Epigenome::Architecture.read_ctcf(options[:ctcf], cell_type: cell_type)
        sites.each_cons(2).map { |first, second| RbBioLab::Epigenome::Architecture.pair(first, second) }
      end

      # +elements+: the candidate regulatory elements over a region and what
      # they are linked to, each with the evidence level of its method.
      def command_elements(options)
        chromosome, start, stop = region_from(options)
        cell_type = cell_type_from(options)
        track = RbBioLab::Epigenome::Regulatory.read_elements(
          options[:track] || raise(Error, "give --track with a cCRE file"), cell_type: cell_type
        )
        claims = RbBioLab::Epigenome::Regulatory.elements_at(
          track, chromosome: chromosome, start: start, stop: stop, cell_type: cell_type
        )
        links = element_links(options, cell_type)
        return @out.puts(JSON.pretty_generate(elements_hash(claims, links))) if options[:json]

        print_claims(claims)
        links.each { |link| @out.puts("LINK        #{link}") }
      end

      # The elements and links as data.
      def elements_hash(claims, links)
        { elements: claims.map(&:to_h), links: links.map(&:to_h) }
      end

      # The links a command was given, narrowed to one element when asked.
      def element_links(options, cell_type)
        return [] unless options[:links]

        links = RbBioLab::Epigenome::Regulatory.read_links(
          options[:links], cell_type: cell_type,
                           method_name: (options[:link_method] || "abc").to_sym
        )
        options[:element] ? RbBioLab::Epigenome::Regulatory.targets_of(links, options[:element]) : links
      end

      # +repeats+: the repeat families over a region and what they mean for a
      # guide and for the validation that follows.
      def command_repeats(options)
        chromosome, start, stop = region_from(options)
        cell_type = cell_type_from(options)
        track = RbBioLab::Epigenome::Repeats.read(
          options[:track] || raise(Error, "give --track with a repeat annotation"),
          cell_type: cell_type
        )
        claims = RbBioLab::Epigenome::Repeats.overlapping(
          track, chromosome: chromosome, start: start, stop: stop, cell_type: cell_type
        )
        return @out.puts(JSON.pretty_generate(claims.map(&:to_h))) if options[:json]

        claims.empty? ? @out.puts("no annotated repeat covers the region") : print_claims(claims)
      end

      # +clock+: a methylation clock's output, reported as the model's output
      # and never as a biological age.
      def command_clock(options)
        name = options[:clock] or raise Error, "give --clock, e.g. horvath"
        value = options[:clock_value] or raise Error, "give --clock-value with your own result"
        reading = RbBioLab::Epigenome::Clocks.report(name, value)
        return @out.puts(JSON.pretty_generate(reading.to_h)) if options[:json]

        reading.lines.each { |line| @out.puts(line) }
      end
    end
  end
end
