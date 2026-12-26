# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require_relative "errors"

module RbBioLab
  # An immutable nucleotide sequence with an identifier and an offset in its
  # parent coordinate system.
  #
  # Coordinates are **0-based and half-open** throughout the domain layer: the
  # first base is at 0 and a range <tt>[start, stop)</tt> excludes +stop+. The
  # GUI and reports render them 1-based inclusive.
  #
  #   seq = RbBioLab::Sequence.new("ACGTTTGCA", id: "demo")
  #   seq.reverse_complement.to_s  # => "TGCAAACGT"
  #   seq.gc_content.round(3)      # => 0.444
  #
  class Sequence
    # IUPAC nucleotide codes accepted in a DNA sequence.
    DNA_ALPHABET = "ACGTRYSWKMBDHVN"

    # Complement of every accepted DNA code, used by #reverse_complement.
    DNA_COMPLEMENT = {
      "A" => "T", "C" => "G", "G" => "C", "T" => "A",
      "R" => "Y", "Y" => "R", "S" => "S", "W" => "W",
      "K" => "M", "M" => "K", "B" => "V", "V" => "B",
      "D" => "H", "H" => "D", "N" => "N"
    }.freeze

    # Unambiguous bases; ambiguity codes are everything else in DNA_ALPHABET.
    UNAMBIGUOUS = %w[A C G T].freeze

    # [String] the sequence itself, upper case.
    attr_reader :data
    # [String, nil] sequence identifier, e.g. a FASTA header or an accession.
    attr_reader :id
    # [String, nil] free-text description from the source file.
    attr_reader :description
    # [Integer] 0-based offset of this sequence in its parent coordinate system.
    attr_reader :offset

    # :call-seq:
    #   Sequence.new(data, id: nil, description: nil, offset: 0) -> sequence
    #
    # Builds a sequence from +data+. Whitespace is removed and the sequence is
    # upper-cased. Raises SequenceError when a character is outside
    # DNA_ALPHABET.
    def initialize(data, id: nil, description: nil, offset: 0)
      @data = data.to_s.gsub(/\s+/, "").upcase.freeze
      invalid = @data.chars.reject { |c| DNA_ALPHABET.include?(c) }.uniq
      raise SequenceError, "invalid nucleotide(s): #{invalid.join(", ")}" unless invalid.empty?

      @id = id&.freeze
      @description = description&.freeze
      @offset = Integer(offset)
      freeze
    end

    # Number of bases.
    def length = @data.length

    # True when the sequence has no bases.
    def empty? = @data.empty?

    # The sequence as a +String+.
    def to_s = @data

    # Base at 0-based position +pos+, or +nil+ when out of range.
    def [](pos) = @data[pos]

    # :call-seq:
    #   subsequence(start, stop) -> sequence
    #
    # The half-open range <tt>[start, stop)</tt> as a new Sequence whose #offset
    # is this sequence's offset plus +start+, so coordinates survive slicing.
    # Raises SequenceError when the range leaves the sequence.
    def subsequence(start, stop)
      raise SequenceError, "range #{start}...#{stop} is reversed" if stop < start
      if start.negative? || stop > length
        raise SequenceError,
              "range #{start}...#{stop} outside 0...#{length}"
      end

      Sequence.new(@data[start...stop], id: @id, description: @description, offset: @offset + start)
    end

    # The reverse complement, preserving #id and #offset.
    def reverse_complement
      Sequence.new(@data.reverse.chars.map { |c| DNA_COMPLEMENT.fetch(c) }.join,
                   id: @id, description: @description, offset: @offset)
    end
    alias revcomp reverse_complement

    # Fraction of G and C among all bases, 0.0 for an empty sequence.
    # Ambiguity codes count towards the denominator only.
    def gc_content
      return 0.0 if empty?

      @data.count("GC").to_f / length
    end

    # True when every base is A, C, G or T.
    def unambiguous? = @data.chars.all? { |c| UNAMBIGUOUS.include?(c) }

    # :call-seq:
    #   melting_temperature -> float
    #
    # Approximate melting temperature in degrees Celsius. Sequences of 13 bases
    # or fewer use the Wallace rule (2 °C per A/T, 4 °C per G/C); longer
    # sequences use the salt-adjusted formula
    # <tt>64.9 + 41 * (GC - 16.4) / length</tt>. For primer design use the
    # nearest-neighbour model added in v0.5 instead.
    def melting_temperature
      return 0.0 if empty?

      gc = @data.count("GC")
      at = @data.count("AT")
      return (2 * at) + (4 * gc) if length <= 13

      64.9 + ((41.0 * (gc - 16.4)) / length)
    end
    alias tm melting_temperature

    # Longest run of a single base, used by the on-target heuristic.
    def longest_homopolymer
      longest = 0
      run = 0
      previous = nil
      @data.each_char do |base|
        run = base == previous ? run + 1 : 1
        previous = base
        longest = run if run > longest
      end
      longest
    end

    # Two sequences are equal when their bases and offsets are equal.
    def ==(other)
      other.is_a?(Sequence) && other.data == @data && other.offset == @offset
    end
    alias eql? ==

    # Hash over bases and offset, so sequences work as Hash keys.
    def hash = [@data, @offset].hash

    # Short inspection string that never dumps a whole chromosome.
    def inspect
      preview = length > 30 ? "#{@data[0, 27]}..." : @data
      "#<RbBioLab::Sequence id=#{@id.inspect} length=#{length} offset=#{@offset} #{preview}>"
    end
  end
end
