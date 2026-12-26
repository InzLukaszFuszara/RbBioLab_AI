# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require_relative "../sequence"
require_relative "../io"

module RbBioLab
  module IO
    # Reader for FASTQ files, the format amplicon sequencing comes back in.
    #
    #   reads = RbBioLab::IO::Fastq.read("amplicon_R1.fastq")
    #   reads.first.mean_quality   # => 36.2
    #
    # Only Phred+33 is read. Phred+64 was retired with the sequencers that
    # wrote it, and guessing between the two from the score range is how a run
    # ends up analysed at the wrong quality: a file whose scores cannot be
    # Phred+33 is refused by name instead.
    module Fastq
      # The ASCII offset of a Phred+33 quality score.
      PHRED_OFFSET = 33

      # Scores above this cannot be Phred+33 from any sequencer in use.
      MAX_PHRED = 60

      # One read: its identifier, its bases and its per-base quality scores.
      Read = Struct.new(:id, :sequence, :qualities, :description, keyword_init: true) do
        # The bases as a plain string.
        def bases = sequence.to_s

        # How long the read is.
        def length = qualities.length

        # The mean quality over the whole read.
        def mean_quality = qualities.empty? ? 0.0 : (qualities.sum / qualities.length.to_f).round(2)

        # Whether every base is at or above +minimum+.
        def clean?(minimum: 20) = qualities.all? { |score| score >= minimum }

        # The read trimmed to its leading run of bases at or above +minimum+.
        def trimmed(minimum: 20)
          stop = qualities.index { |score| score < minimum } || qualities.length
          Read.new(id: id, description: description, qualities: qualities.first(stop),
                   sequence: Sequence.new(bases[0, stop], id: id))
        end
      end

      module_function

      # :call-seq:
      #   Fastq.read(path) -> array of Read
      #
      # Reads every record in the file at +path+.
      def read(path)
        parse(File.read(path))
      end

      # :call-seq:
      #   Fastq.parse(text) -> array of Read
      #
      # Parses FASTQ +text+. Raises FormatError when a record is truncated, when
      # the sequence and quality lines are of different lengths, or when the
      # scores cannot be Phred+33.
      def parse(text)
        lines = text.to_s.each_line.map(&:chomp).reject(&:empty?)
        raise FormatError, "not FASTQ: no '@' header found" if lines.empty? || !lines.first.start_with?("@")

        lines.each_slice(4).map { |record| record_for(record) }
      end

      # One Read from the four lines of a record.
      def record_for(record)
        raise FormatError, "truncated FASTQ record: #{record.length} line(s), expected 4" unless
          record.length == 4

        header, bases, separator, quality = record
        raise FormatError, "FASTQ record #{header} has no '+' separator" unless separator.start_with?("+")
        unless bases.length == quality.length
          raise FormatError, "FASTQ record #{header} has #{bases.length} base(s) and " \
                             "#{quality.length} quality score(s)"
        end

        id, description = header[1..].strip.split(/\s+/, 2)
        Read.new(id: id, description: description, sequence: Sequence.new(bases.upcase, id: id),
                 qualities: scores_for(quality, id))
      end

      # The Phred+33 scores of a quality line.
      def scores_for(quality, id)
        quality.each_char.map do |character|
          score = character.ord - PHRED_OFFSET
          unless score.between?(0, MAX_PHRED)
            raise FormatError, "quality score #{score} in read #{id} is not Phred+33; " \
                               "RbBioLab AI does not guess between Phred+33 and Phred+64"
          end

          score
        end
      end

      # :call-seq:
      #   Fastq.write(path, reads) -> integer
      #
      # Writes +reads+ back out and returns how many records were written.
      def write(path, reads)
        File.write(path, dump(reads))
        reads.length
      end

      # The FASTQ text of +reads+.
      def dump(reads)
        reads.map do |entry|
          header = [entry.id, entry.description].compact.join(" ")
          quality = entry.qualities.map { |score| (score + PHRED_OFFSET).chr }.join
          "@#{header}\n#{entry.bases}\n+\n#{quality}\n"
        end.join
      end
    end
  end
end
