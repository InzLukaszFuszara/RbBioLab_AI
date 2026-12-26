# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require_relative "../errors"
require_relative "../assay"

module RbBioLab
  module Assay
    # Sanger traces, read from an ABIF file or from a plain table.
    #
    #   trace = RbBioLab::Assay::Sanger.read("edited.ab1")
    #   trace.bases          # the base calls
    #   trace.channel(:A)    # the A trace, one value per scan
    #
    # ABIF is the format every capillary sequencer writes: a four-byte +ABIF+
    # magic, a version, and a directory of tagged entries. RbBioLab AI reads the
    # entries it needs and ignores the rest, rather than claiming to understand
    # a format it only partly parses: an entry it cannot find is named in the
    # error.
    module Sanger
      # The magic bytes at the start of an ABIF file.
      MAGIC = "ABIF"

      # The size of one directory entry, in bytes.
      ENTRY_SIZE = 28

      # The four processed trace channels, in the order ABIF stores them.
      CHANNELS = %i[G A T C].freeze

      # One trace: the base calls and the four channels behind them.
      Trace = Struct.new(:id, :bases, :channels, :peaks, :source, keyword_init: true) do
        # One channel by its base.
        def channel(base)
          channels.fetch(base.to_s.upcase.to_sym) do
            raise UnknownComponentError, "no #{base} channel in this trace; " \
                                         "channels: #{channels.keys.join(", ")}"
          end
        end

        # How many scans the trace holds.
        def length = channels.values.first&.length.to_i

        # How many bases were called.
        def base_count = bases.length

        # The four channel values at the peak of base +index+.
        def column(index)
          scan = peaks[index] or raise SequenceError, "no peak recorded for base #{index}"
          CHANNELS.to_h { |base| [base, channels.fetch(base)[scan].to_i] }
        end

        # The fraction of each base at the peak of base +index+: what TIDE
        # decomposes into indel fractions.
        def proportions(index)
          values = column(index)
          total = values.values.sum
          return values.transform_values { 0.0 } if total.zero?

          values.transform_values { |value| (value / total.to_f).round(4) }
        end
      end

      module_function

      # :call-seq:
      #   Sanger.read(path) -> trace
      #
      # Reads an ABIF (.ab1) file, or a comma-separated table of
      # +scan,G,A,T,C+ when the file does not start with the ABIF magic.
      def read(path)
        data = File.binread(path)
        return parse_table(File.read(path), File.basename(path)) unless data.start_with?(MAGIC)

        parse(data, File.basename(path))
      end

      # :call-seq:
      #   Sanger.parse(data, id = nil) -> trace
      #
      # Parses ABIF +data+. Raises FormatError when the magic is missing or a
      # needed entry is not in the directory.
      def parse(data, id = nil)
        raise FormatError, "not an ABIF file: no #{MAGIC} magic" unless data.start_with?(MAGIC)

        directory = directory_of(data)
        channels = CHANNELS.each_with_index.to_h do |base, index|
          [base, short_array(entry_data(data, directory, "DATA", 9 + index))]
        end
        Trace.new(id: id, source: :abif, channels: channels,
                  bases: entry_data(data, directory, "PBAS", 1).upcase,
                  peaks: short_array(entry_data(data, directory, "PLOC", 1)))
      end

      # The directory entries, keyed by tag and number.
      #
      # The root directory entry sits at byte 6 of the header: its element count
      # says how many entries there are and its data offset says where they
      # start.
      def directory_of(data)
        count = data[18, 4].unpack1("N").to_i
        offset = data[26, 4].unpack1("N").to_i
        raise FormatError, "ABIF file has an empty directory" if count.zero?

        entries_from(data, count, offset)
      end

      # Reads +count+ entries starting at +offset+.
      def entries_from(data, count, offset)
        (0...count).each_with_object({}) do |index, directory|
          entry = data[offset + (index * ENTRY_SIZE), ENTRY_SIZE]
          next if entry.nil? || entry.length < ENTRY_SIZE

          tag, number, _type, _width, _count, size, position = entry.unpack("a4NnnNNN")
          directory[[tag, number]] = [size, position]
        end
      end

      # The bytes of one entry. Up to four bytes are stored in the entry
      # itself, where the offset field would otherwise be.
      def entry_data(data, directory, tag, number)
        found = directory[[tag, number]]
        raise FormatError, "ABIF file has no #{tag} entry #{number}" if found.nil?

        size, position = found
        return [position].pack("N")[0, size] if size <= 4

        data[position, size].to_s
      end

      # A big-endian array of 16-bit values.
      def short_array(bytes) = bytes.to_s.unpack("n*").map { |value| value > 32_767 ? value - 65_536 : value }

      # :call-seq:
      #   Sanger.parse_table(text, id = nil) -> trace
      #
      # Parses a +scan,G,A,T,C+ table, which is what an instrument export or a
      # test fixture gives when there is no ABIF file. The base call of each
      # scan is its tallest channel, and every scan is a peak.
      def parse_table(text, id = nil)
        rows = text.to_s.each_line.map(&:chomp).reject { |line| line.empty? || line.start_with?("#", "scan") }
        raise FormatError, "not a trace table: no rows" if rows.empty?

        values = rows.map { |row| row.split(",").map { |field| field.strip.to_i } }
        channels = CHANNELS.each_with_index.to_h { |base, index| [base, values.map { |row| row[index + 1] }] }
        Trace.new(id: id, source: :table, channels: channels, peaks: (0...values.length).to_a,
                  bases: values.each_index.map { |scan| tallest(channels, scan) }.join)
      end

      # The base with the tallest channel at this scan.
      def tallest(channels, scan)
        CHANNELS.max_by { |base| channels.fetch(base)[scan].to_i }.to_s
      end
    end
  end
end
