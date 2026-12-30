# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

module RbBioLab
  module IO
    # A reader for SAM, the text form of an alignment.
    #
    # It reads what the modified-base reader needs and no more: the name, the
    # flags, where the read aligned, its CIGAR, its bases and its tags. BAM is
    # the same records in a binary container, and the open route from BAM to
    # SAM is +samtools view+, which installs like any other tool behind the
    # pipeline API rather than being carried inside this application.
    module Sam
      # The flag bits this reader reads.
      FLAGS = { unmapped: 0x4, reverse: 0x10, secondary: 0x100,
                supplementary: 0x800 }.freeze

      # One alignment record.
      Record = Struct.new(:name, :flag, :reference, :position, :mapping_quality, :cigar,
                          :sequence, :quality, :tags, keyword_init: true) do
        # True when the read aligned to the reverse strand, so its bases are
        # written here reverse-complemented.
        def reverse? = flag.anybits?(FLAGS[:reverse])

        # True when the read did not align at all.
        def unmapped? = flag.anybits?(FLAGS[:unmapped])

        # True when this is not the read's primary alignment.
        def secondary?
          flag.anybits?(FLAGS[:secondary]) || flag.anybits?(FLAGS[:supplementary])
        end

        # True when the aligner cut bases off the read and did not keep them.
        def hard_clipped? = cigar.to_s.include?("H")

        # The CIGAR as pairs of length and operation.
        def operations = cigar.to_s.scan(/(\d+)([MIDNSHP=X])/).map { |n, op| [n.to_i, op] }

        # A tag's value, or nil.
        def tag(name) = tags[name.to_s]
      end

      module_function

      # :call-seq:
      #   Sam.records(path) -> array
      #
      # Every alignment record of a SAM file, header lines left out.
      def records(path)
        raise Error, "no such file: #{path}" unless File.exist?(path)

        File.readlines(path, chomp: true).filter_map do |line|
          next if line.empty? || line.start_with?("@")

          record(line)
        end
      end

      # :call-seq:
      #   Sam.record(line) -> record
      #
      # One alignment line, with its tags read into a hash keyed by tag name.
      def record(line)
        fields = line.split("\t")
        if fields.length < 11
          raise Error, "a SAM record needs at least 11 fields, this one has " \
                       "#{fields.length}"
        end

        Record.new(name: fields[0], flag: Integer(fields[1]), reference: fields[2],
                   position: Integer(fields[3]), mapping_quality: Integer(fields[4]),
                   cigar: fields[5], sequence: fields[9].to_s.upcase, quality: fields[10],
                   tags: tags_of(fields[11..] || [])).freeze
      end

      # The optional fields, as a hash of name to value. A +B+ array is read
      # into an array of integers, which is what +ML+ needs.
      def tags_of(fields)
        fields.to_h do |field|
          name, kind, value = field.split(":", 3)
          [name, value_of(kind, value)]
        end
      end

      # One tag's value, in the type its letter declares.
      def value_of(kind, value)
        case kind
        when "i" then Integer(value)
        when "f" then Float(value)
        when "B" then value.to_s.split(",")[1..].to_a.map { |entry| Integer(entry) }
        else value
        end
      end
    end
  end
end
