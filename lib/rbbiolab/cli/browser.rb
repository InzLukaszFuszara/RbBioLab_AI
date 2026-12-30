# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

module RbBioLab
  class CLI
    # The commands of the genome browser, added in v3.0.0: +browse+,
    # +heatmap+, +contacts+, +residues+, +linear+ and +ions+.
    #
    # Every one of them answers in two parts: the table of what the view draws,
    # which is what a report carries, and, where +--output+ is given, the frame
    # itself as a PNG. The table is the answer; the picture is a way of reading
    # it, and neither says anything the other does not.
    module Browser
      private

      # +browse+: the multi-track browser over one locus in one biosample.
      def command_browse(options)
        view = RbBioLab::Browser::Tracks.view(
          cell_type: options[:cell_type].to_s,
          locus: RbBioLab::Browser::Input.locus(options[:locus] || "0-1000"),
          layers: RbBioLab::Browser::Input.layers(options[:layers] || {})
        )
        print_view(view, options)
      end

      # +heatmap+: amplicon methylation, one row per read.
      def command_heatmap(options)
        reads = Array(options[:reads])
        raise Error, "give --reads, one string per read" if reads.empty?

        positions = Array(options[:positions])
        positions = (1..reads.map(&:length).max).to_a if positions.empty?
        view = RbBioLab::Browser::MethylationMap.view(
          reads: reads, positions: positions, phased: options[:phased] ? true : false
        )
        print_view(view, options)
      end

      # +contacts+: the matrix, its boundaries, its loops and what is in reach.
      def command_contacts(options)
        matrix = RbBioLab::Browser::Input.matrix(options[:matrix] || [])
        raise Error, "give --matrix, one row per bin" if matrix.empty?

        view = RbBioLab::Browser::Contacts.view(
          matrix: matrix, bins: Array(options[:bins]),
          bin_size: options[:bin_size] || 10_000,
          boundaries: Array(options[:boundaries]), loops: contact_loops(options),
          genes: contact_genes(options), target: options[:position]
        )
        print_view(view, options)
      end

      # +residues+: the patient's variants on a structure.
      def command_residues(options)
        path = options[:structure_file] or
          raise Error, "give --structure-file, the structure to draw"
        structure = RbBioLab::Model::Structure.read(path)
        view = RbBioLab::Browser::StructureView.view(
          structure: structure,
          variants: RbBioLab::Browser::Input.variants(options[:variant_residues] || [])
        )
        print_view(view, options)
      end

      # +linear+: domains, PTMs, epitopes and peptide coverage on one ruler.
      def command_linear(options)
        length = options[:residue_count] or
          raise Error, "give --residue-count, the protein's length"
        view = RbBioLab::Browser::ProteinView.view(
          length: length, domains: protein_domains(options),
          ptms: Array(options[:ptms]).map { |site| { site: site } },
          epitopes: RbBioLab::Browser::Input.spans(options[:epitopes] || [])
                                            .map { |start, stop| { start: start, stop: stop } },
          coverage: RbBioLab::Browser::Input.spans(options[:coverage] || []),
          edit_region: edit_region(options)
        )
        print_view(view, options)
      end

      # +ions+: a spectrum with its b and y ions annotated.
      def command_ions(options)
        peptide = options[:peptide] or raise Error, "give --peptide, what the spectrum is read against"
        view = RbBioLab::Browser::Spectrum.view(
          peaks: RbBioLab::Browser::Input.peaks(options[:peaks] || []), peptide: peptide,
          charge: options[:charge] || 1,
          tolerance: options[:mass_tolerance] || RbBioLab::Browser::Spectrum::TOLERANCE
        )
        print_view(view, options)
      end

      # The loops drawn over a contact matrix.
      def contact_loops(options)
        RbBioLab::Browser::Input.spans(options[:arcs] || [])
      end

      # The genes a reach panel is drawn from, as name=start-stop pairs.
      def contact_genes(options)
        (options[:reach_genes] || {}).map do |name, span|
          start, stop = RbBioLab::Browser::Input.spans([span.to_s]).first
          { name: name, start: start, stop: stop }
        end
      end

      # The domains on the protein ruler, as name=start-stop pairs.
      def protein_domains(options)
        (options[:ruler_domains] || {}).map do |name, span|
          start, stop = RbBioLab::Browser::Input.spans([span.to_s]).first
          { name: name, start: start, stop: stop }
        end
      end

      # The residues an edit changes, where the user gave them.
      def edit_region(options)
        return nil if options[:edit_region].nil?

        start, stop = RbBioLab::Browser::Input.spans([options[:edit_region]]).first
        (start..stop)
      end

      # Prints a view: its table, its sentences, and the frame where a path was
      # given. The path is reported with the bytes written, because a frame
      # nobody can find was not delivered.
      def print_view(view, options)
        return @out.puts(JSON.pretty_generate(view.to_h)) if options[:json]

        @out.puts(view.title)
        @out.puts(view.columns.join("  "))
        view.rows.each { |row| @out.puts(row.join("  ")) }
        view.notes.each { |line| @out.puts(line) }
        return if options[:output].nil?

        written = view.write(options[:output])
        @out.puts("frame: #{options[:output]} (#{written} bytes, drawn by the CPU rasteriser)")
      end
    end
  end
end
