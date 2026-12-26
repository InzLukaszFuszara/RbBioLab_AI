# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require_relative "../sequence"
require_relative "../io"

module RbBioLab
  module IO
    # Reader and writer for FASTA files.
    #
    #   records = RbBioLab::IO::Fasta.read("examples/HBB_exon1.fa")
    #   records.first.id  # => "HBB_exon1"
    #
    module Fasta
      # Default number of bases per line when writing.
      LINE_WIDTH = 60

      module_function

      # :call-seq:
      #   Fasta.read(path) -> array of Sequence
      #
      # Reads every record in the file at +path+. Raises FormatError when the
      # file does not start with a header line.
      def read(path)
        parse(File.read(path))
      end

      # :call-seq:
      #   Fasta.parse(text) -> array of Sequence
      #
      # Parses FASTA +text+. The header is split on the first run of whitespace
      # into the identifier and the description.
      def parse(text)
        lines = text.to_s.each_line.map(&:chomp).reject { |l| l.empty? || l.start_with?(";") }
        raise FormatError, "not FASTA: no '>' header found" if lines.empty? || !lines.first.start_with?(">")

        records = []
        id = nil
        description = nil
        buffer = +""

        lines.each do |line|
          if line.start_with?(">")
            records << build(id, description, buffer) unless id.nil?
            id, description = line[1..].strip.split(/\s+/, 2)
            buffer = +""
          else
            buffer << line.strip
          end
        end
        records << build(id, description, buffer) unless id.nil?
        records
      end

      # :call-seq:
      #   Fasta.write(path, sequences, line_width: LINE_WIDTH) -> integer
      #
      # Writes +sequences+ to +path+ and returns the number of records written.
      def write(path, sequences, line_width: LINE_WIDTH)
        File.write(path, dump(sequences, line_width: line_width))
        Array(sequences).length
      end

      # :call-seq:
      #   Fasta.dump(sequences, line_width: LINE_WIDTH) -> string
      #
      # Renders +sequences+ as FASTA text.
      def dump(sequences, line_width: LINE_WIDTH)
        Array(sequences).map do |seq|
          header = [seq.id || "sequence", seq.description].compact.join(" ")
          body = seq.to_s.scan(/.{1,#{line_width}}/).join("\n")
          ">#{header}\n#{body}\n"
        end.join
      end

      # Builds one record; private helper of .parse.
      def build(id, description, buffer)
        Sequence.new(buffer, id: id, description: description)
      end
      private_class_method :build
    end
  end
end
