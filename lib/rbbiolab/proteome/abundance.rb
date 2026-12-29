# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require_relative "../errors"
require_relative "../evidence"
require_relative "../epigenome/cell_type"
require_relative "../proteome"

module RbBioLab
  module Proteome
    # How much protein there is, and where in the cell it sits, read from the
    # user's own PaxDb or Human Protein Atlas download.
    #
    # Abundance is a per-tissue, per-cell-type measurement, like everything in
    # the epigenome modules, and for the same reason: a protein abundant in
    # liver says nothing about the same protein in a T cell. So the tissue is
    # carried on every reading, and a reading from one tissue is never offered
    # as an answer about another.
    #
    #   table = RbBioLab::Proteome::Abundance.read_paxdb("9606-HPA.txt",
    #                                                    tissue: "liver")
    #   table.for("P68871").ppm
    #
    # Nothing here converts parts per million into copies per cell: that needs
    # a cell volume and a total protein mass the file does not carry, and the
    # conversion would look like a measurement.
    module Abundance
      # Said wherever an abundance is reported.
      TISSUE_IS_THE_MEASUREMENT =
        "An abundance is a measurement in one tissue or cell type. A protein abundant where " \
        "it was measured may be absent in the cells you will edit, and the reverse. Nothing " \
        "here extrapolates between tissues."

      # Said wherever someone might expect copies per cell.
      NO_COPY_NUMBER =
        "Reported in parts per million of the proteome, as the source reports it. Converting " \
        "that to copies per cell needs a cell volume and a total protein content that this " \
        "file does not carry, so no copy number is given."

      # One protein's abundance in one tissue.
      Reading = Struct.new(:protein, :ppm, :tissue, :organism, :source, :evidence,
                           keyword_init: true) do
        # The reading as a claim carrying its evidence level.
        def claim
          Evidence.claim("#{protein}: #{ppm} ppm of the proteome", evidence,
                         source: source, biosample: tissue)
        end

        # Hash form for reports, the command line and the windows.
        def to_h
          { protein: protein, ppm: ppm, tissue: tissue, organism: organism,
            source: source, evidence: evidence }.compact
        end
      end

      # One protein's reported localisation.
      Location = Struct.new(:protein, :gene, :locations, :reliability, :tissue, :source,
                            keyword_init: true) do
        # Hash form for reports and windows.
        def to_h
          { protein: protein, gene: gene, locations: locations, reliability: reliability,
            tissue: tissue, source: source }.compact
        end

        # The localisation as one line.
        def to_s
          "#{gene || protein}: #{Array(locations).join(", ")}" \
            "#{" (#{reliability})" if reliability}"
        end
      end

      # A set of readings from one file.
      class Table
        # [Array<Reading>] the readings, in file order.
        attr_reader :readings
        # [String] the tissue or cell type they were measured in.
        attr_reader :tissue
        # [String] where the file came from.
        attr_reader :source

        # :call-seq:
        #   Table.new(readings, tissue:, source:) -> table
        #
        # Groups the readings of one file. Abundance.read_paxdb builds one.
        def initialize(readings, tissue:, source:)
          @readings = readings.freeze
          @tissue = tissue.to_s.freeze
          @source = source.freeze
          @index = readings.to_h { |reading| [reading.protein, reading] }.freeze
          freeze
        end

        # The reading for one protein, or nil when the file does not hold it.
        # Nil means not measured in this file, which is not the same as absent
        # from the tissue, and the notes say so.
        def for(protein) = @index[protein.to_s]

        # The readings ordered by abundance, most abundant first.
        def ranked = @readings.sort_by { |reading| -reading.ppm }

        # What has to be said with any answer from this table.
        def notes
          ["#{@readings.length} protein(s) measured in #{@tissue}, from #{@source}.",
           TISSUE_IS_THE_MEASUREMENT, NO_COPY_NUMBER,
           "A protein absent from this file was not measured in it. That is not a " \
           "measurement of absence."]
        end
      end

      module_function

      # :call-seq:
      #   Abundance.read_paxdb(path, tissue:, organism: "Homo sapiens") -> Table
      #
      # A PaxDb abundance file: comment lines, then columns holding an internal
      # id, the protein id and the abundance in parts per million.
      def read_paxdb(path, tissue:, organism: "Homo sapiens")
        raise ValidationError, TISSUE_IS_THE_MEASUREMENT if tissue.to_s.empty?

        readings = File.readlines(path.to_s).filter_map do |line|
          next if line.strip.empty? || line.start_with?("#", "internal_id")

          fields = line.strip.split(/\t|\s+/)
          raise FormatError, "expected at least three columns: #{line.strip}" if fields.length < 3

          Reading.new(protein: fields[1].to_s.split(".").last, ppm: Float(fields[2]),
                      tissue: tissue, organism: organism,
                      source: "PaxDb #{File.basename(path.to_s)}, CC BY 4.0",
                      evidence: :replicated)
        end
        Table.new(readings, tissue: tissue, source: "PaxDb #{File.basename(path.to_s)}")
      end

      # :call-seq:
      #   Abundance.read_atlas_locations(path) -> array of Location
      #
      # The subcellular-location export of the Human Protein Atlas: a
      # tab-separated file whose header names the columns, with the locations
      # separated by commas inside one cell.
      def read_atlas_locations(path)
        rows = File.readlines(path.to_s).map { |line| line.chomp.split("\t") }
        raise FormatError, "the export has no header row" if rows.empty?

        header = rows.shift.map { |cell| cell.strip.downcase }
        rows.reject { |row| row.compact.empty? }.map do |row|
          fields = header.zip(row).to_h
          Location.new(protein: fields["uniprot"], gene: fields["gene name"] || fields["gene"],
                       locations: locations_of(fields),
                       reliability: fields["reliability"] || fields["reliability (ic)"],
                       tissue: fields["cell line"] || "the cell lines the atlas used",
                       source: "Human Protein Atlas #{File.basename(path.to_s)}, CC BY 4.0")
        end
      end

      # The locations a row names, whichever column the export used.
      def locations_of(fields)
        text = fields["main location"] || fields["subcellular main location"] ||
               fields["go id"] || ""
        text.split(/[,;]/).map(&:strip).reject(&:empty?)
      end

      private_class_method :locations_of
    end
  end
end
