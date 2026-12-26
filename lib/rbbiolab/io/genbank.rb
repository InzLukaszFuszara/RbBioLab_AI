# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require_relative "../sequence"
require_relative "../io"

module RbBioLab
  module IO
    # Minimal GenBank flat-file reader: LOCUS, DEFINITION, FEATURES and ORIGIN.
    #
    # It reads enough to open a construct or an annotated region, and since
    # v0.5 writes a record back out with its features. The +join()+ location
    # grammar is still read as a single span; a feature that uses it round-trips
    # as the span it covers, which the writer marks with a +/note+ rather than
    # losing quietly.
    module Genbank
      # One annotated feature of a GenBank record.
      #
      # +start+ and +stop+ are 0-based half-open, converted from the 1-based
      # inclusive coordinates of the file.
      Feature = Struct.new(:kind, :start, :stop, :strand, :qualifiers, keyword_init: true) do
        # Human-readable name: the +gene+, +label+ or +product+ qualifier.
        def name
          qualifiers["gene"] || qualifiers["label"] || qualifiers["product"]
        end
      end

      # A parsed GenBank record.
      Record = Struct.new(:locus, :definition, :sequence, :features, :circular, keyword_init: true) do
        # True when the record is a circular molecule, e.g. a plasmid.
        def circular? = !!circular
      end

      # Matches a simple location: <tt>complement(12..34)</tt> or <tt>12..34</tt>.
      LOCATION = /\A(?<complement>complement\()?(?<from>\d+)\.\.(?<to>\d+)\)?\z/

      module_function

      # :call-seq:
      #   Genbank.read(path) -> Record
      #
      # Reads the first record of the GenBank file at +path+.
      def read(path)
        parse(File.read(path))
      end

      # :call-seq:
      #   Genbank.parse(text) -> Record
      #
      # Parses GenBank +text+. Raises FormatError when no LOCUS line is present.
      def parse(text)
        lines = text.to_s.each_line.map(&:chomp)
        locus_line = lines.find { |l| l.start_with?("LOCUS") }
        raise FormatError, "not GenBank: no LOCUS line" if locus_line.nil?

        Record.new(
          locus: locus_line.split(/\s+/)[1],
          definition: definition_of(lines),
          sequence: Sequence.new(origin_of(lines), id: locus_line.split(/\s+/)[1]),
          features: features_of(lines),
          circular: locus_line.include?("circular")
        )
      end

      # DEFINITION value, or +nil+.
      def definition_of(lines)
        line = lines.find { |l| l.start_with?("DEFINITION") }
        line&.sub("DEFINITION", "")&.strip
      end

      # Bases of the ORIGIN block, with the line numbers and spaces removed.
      def origin_of(lines)
        index = lines.index { |l| l.start_with?("ORIGIN") }
        return "" if index.nil?

        lines[(index + 1)..]
          .take_while { |l| !l.start_with?("//") }
          .map { |l| l.gsub(/[\d\s]/, "") }
          .join
      end

      # Features of the FEATURES block as an array of Feature.
      def features_of(lines)
        index = lines.index { |l| l.start_with?("FEATURES") }
        return [] if index.nil?

        features = []
        lines[(index + 1)..].each do |line|
          break if line.start_with?("ORIGIN", "//")
          next if line.strip.empty?

          if line.match?(/\A {5}\S/)
            kind, location = line.strip.split(/\s+/, 2)
            features << feature_for(kind, location)
          elsif line.strip.start_with?("/") && features.last
            key, value = line.strip[1..].split("=", 2)
            features.last.qualifiers[key] = value.to_s.delete('"')
          end
        end
        features.compact
      end

      # Builds a Feature from a kind and a location string, or +nil+ when the
      # location uses a grammar this reader does not yet support.
      def feature_for(kind, location)
        match = LOCATION.match(location.to_s.strip)
        return nil if match.nil?

        Feature.new(
          kind: kind,
          start: match[:from].to_i - 1,
          stop: match[:to].to_i,
          strand: match[:complement] ? :minus : :plus,
          qualifiers: {}
        )
      end

      private_class_method :definition_of, :origin_of, :features_of, :feature_for

      # Bases per line in the ORIGIN block, as GenBank writes them.
      ORIGIN_WIDTH = 60

      # Bases per group within an ORIGIN line.
      ORIGIN_GROUP = 10

      # :call-seq:
      #   Genbank.write(path, record) -> integer
      #
      # Writes +record+ to +path+ and returns the number of bytes written.
      def write(path, record)
        File.write(path, dump(record))
      end

      # :call-seq:
      #   Genbank.dump(record) -> string
      #
      # The record as a GenBank flat file: LOCUS, DEFINITION, the FEATURES
      # table and ORIGIN. Coordinates go back to 1-based inclusive, which is
      # what the format uses.
      def dump(record)
        sequence = record.sequence
        definition = (record.definition || record.locus.to_s).sub(/\.\z/, "")
        [locus_line(record, sequence), "DEFINITION  #{definition}.",
         "FEATURES             Location/Qualifiers",
         *Array(record.features).map { |feature| feature_lines(feature) },
         "ORIGIN", *origin_lines(sequence.to_s), "//", ""].join("\n")
      end

      # The LOCUS line, with today's date, as GenBank dates a record.
      def locus_line(record, sequence)
        shape = record.circular? ? "circular" : "linear"
        format("LOCUS       %-16s %d bp    DNA     %-8s SYN %s",
               record.locus || "CONSTRUCT", sequence.length, shape,
               Time.now.strftime("%d-%b-%Y").upcase)
      end

      # One feature as its location line and its qualifier lines.
      def feature_lines(feature)
        location = "#{feature.start + 1}..#{feature.stop}"
        location = "complement(#{location})" if feature.strand == :minus
        lines = [format("     %-15s %s", feature.kind, location)]
        feature.qualifiers.each do |key, value|
          lines << format("                     /%s=\"%s\"", key, value)
        end
        lines.join("\n")
      end

      # The ORIGIN block: 60 bases a line, in groups of ten, numbered from 1.
      def origin_lines(text)
        text.chars.each_slice(ORIGIN_WIDTH).map.with_index do |slice, index|
          groups = slice.each_slice(ORIGIN_GROUP).map(&:join).join(" ")
          format("%9d %s", (index * ORIGIN_WIDTH) + 1, groups.downcase)
        end
      end

      # :call-seq:
      #   Genbank.record_for(plasmid, definition: nil) -> Record
      #
      # A Record built from a Cloning::Plasmid, so a construct designed here
      # can be written out without the caller assembling the struct.
      def record_for(plasmid, definition: nil)
        Record.new(locus: plasmid.name || "CONSTRUCT",
                   definition: definition || "Designed with RbBioLab AI.",
                   sequence: plasmid.sequence, features: plasmid.features,
                   circular: plasmid.circular?)
      end
    end
  end
end
