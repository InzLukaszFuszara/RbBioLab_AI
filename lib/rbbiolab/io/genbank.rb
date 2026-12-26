# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require_relative "../sequence"
require_relative "../io"

module RbBioLab
  module IO
    # Minimal GenBank flat-file reader: LOCUS, DEFINITION, FEATURES and ORIGIN.
    #
    # It reads enough to open a construct or an annotated region; the full
    # round-trip writer, qualifiers with line continuations and the +join()+
    # location grammar arrive with the plasmid editor in v0.5.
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
    end
  end
end
