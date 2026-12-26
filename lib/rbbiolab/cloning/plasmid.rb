# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require_relative "../errors"
require_relative "../sequence"
require_relative "../codon_table"
require_relative "../io/genbank"
require_relative "../cloning"
require_relative "enzyme"

module RbBioLab
  module Cloning
    # A plasmid or a linear construct: a sequence, the features annotated on
    # it, and whether it is circular.
    #
    #   plasmid = RbBioLab::Cloning::Plasmid.new(text, name: "pU6-sgRNA")
    #   plasmid.sites(:BbsI).length    # => 2
    #   plasmid.unique_cutters.first   # => an Enzyme that cuts exactly once
    #   plasmid.digest(:EcoRI, :BamHI) # => the fragments, in map order
    #
    # Circularity is honoured everywhere: a site that straddles the origin is
    # found, a digest of a circular plasmid with one cutter gives one linear
    # fragment, and #subsequence may wrap.
    class Plasmid
      # A restriction site found on the map.
      Site = Struct.new(:enzyme, :position, :top_cut, :bottom_cut, :strand, keyword_init: true) do
        # Overhang the cut at this site leaves, as the top-strand bases between
        # the two cuts, 5' to 3'.
        def overhang_length = (bottom_cut - top_cut).abs
      end

      # One end of a fragment: the single-stranded bases that protrude and
      # which strand they are on.
      #
      # The bases are always written 5' to 3' along the top strand of the
      # junction, so two ends ligate when their sequences are equal and their
      # kinds match; that is also how Golden Gate overhangs are compared.
      End = Struct.new(:sequence, :kind, :enzyme, keyword_init: true) do
        # True when this end can be ligated to +other+.
        def compatible_with?(other)
          kind == other.kind && sequence == other.sequence
        end

        # True when the end is blunt.
        def blunt? = kind == :blunt

        # The same end seen from the other strand.
        def flip
          End.new(sequence: sequence.empty? ? "" : Sequence.new(sequence).reverse_complement.to_s,
                  kind: kind, enzyme: enzyme)
        end
      end

      # A fragment of a digest.
      Fragment = Struct.new(:sequence, :start, :stop, :left, :right, keyword_init: true) do
        # Length of the fragment's top strand.
        def length = sequence.length

        # The same fragment read from the other strand: an insert goes into a
        # vector in whichever orientation its ends allow.
        #
        # The new top strand is the old bottom strand, which is not the reverse
        # complement of the old top strand: a cut that leaves an overhang puts
        # the two strands' ends four bases apart, and ignoring that shift loses
        # or repeats the overhang at a junction.
        def flip
          Fragment.new(sequence: Sequence.new(bottom_strand).reverse_complement.to_s,
                       start: start, stop: stop, left: right.flip, right: left.flip)
        end

        # The fragment's bottom strand, written along the plus strand.
        def bottom_strand
          width = left.sequence.length
          return sequence if width.zero?

          if left.kind == :five_prime
            sequence[width..].to_s + right.sequence
          else
            left.sequence + sequence[0, [sequence.length - width, 0].max].to_s
          end
        end
      end

      # [String, nil] the construct's name, used in reports and exports.
      attr_reader :name
      # [Sequence] the sequence itself.
      attr_reader :sequence
      # [Array<RbBioLab::IO::Genbank::Feature>] features annotated on the map.
      attr_reader :features

      # :call-seq:
      #   Plasmid.new(sequence, name: nil, circular: true, features: []) -> plasmid
      #
      # Builds a construct from +sequence+, which may be a Sequence or a
      # String.
      def initialize(sequence, name: nil, circular: true, features: [])
        @sequence = sequence.is_a?(Sequence) ? sequence : Sequence.new(sequence)
        @name = name&.freeze
        @circular = circular
        @features = features.freeze
        freeze
      end

      # Builds a construct from a parsed GenBank record.
      def self.from_genbank(record)
        new(record.sequence, name: record.locus, circular: record.circular?,
                             features: record.features)
      end

      # Number of base pairs.
      def length = @sequence.length

      # True when the construct is circular.
      def circular? = @circular

      # The sequence as a String.
      def to_s = @sequence.to_s

      # Base at +position+, wrapping round the origin when the construct is
      # circular.
      def [](position) = @sequence.to_s[wrap(position)]

      # :call-seq:
      #   subsequence(start, stop) -> string
      #
      # The half-open range <tt>[start, stop)</tt>, wrapping round the origin
      # when the construct is circular and +stop+ is past its end.
      def subsequence(start, stop)
        text = @sequence.to_s
        return text[start...stop].to_s unless circular?

        (start...stop).map { |position| text[wrap(position)] }.join
      end

      # :call-seq:
      #   sites(*enzymes) -> array
      #
      # Every site of the named enzymes, in map order. Called without an
      # enzyme, searches the whole registry. Enzymes may be given by name or as
      # Enzyme objects.
      def sites(*enzymes)
        wanted = enzymes.empty? ? Enzyme.all : enzymes.map { |entry| resolve(entry) }
        wanted.flat_map { |enzyme| sites_of(enzyme) }.sort_by(&:position)
      end

      # The enzymes from +candidates+ that cut exactly once, which are the ones
      # a cloning step can use. Defaults to the whole registry.
      def unique_cutters(candidates = Enzyme.all)
        candidates.select { |enzyme| sites_of(resolve(enzyme)).length == 1 }
      end

      # The enzymes from +candidates+ that do not cut at all, which are the ones
      # safe to add to an insert. Defaults to the whole registry.
      def non_cutters(candidates = Enzyme.all)
        candidates.select { |enzyme| sites_of(resolve(enzyme)).empty? }
      end

      # :call-seq:
      #   digest(*enzymes) -> array
      #
      # Digests the construct and returns the fragments in map order, each with
      # the ends the enzymes left. A circular construct cut once gives one
      # linear fragment; a construct no enzyme cuts gives itself back, with
      # blunt ends when it is linear.
      def digest(*enzymes)
        cuts = sites(*enzymes).sort_by(&:top_cut)
        return [whole_fragment] if cuts.empty?

        circular? ? circular_fragments(cuts) : linear_fragments(cuts)
      end

      # :call-seq:
      #   orfs(min_codons: 50) -> array
      #
      # Open reading frames of at least +min_codons+ codons, on both strands,
      # as GenBank features with a +/translation+ qualifier. Frames are read
      # from ATG to the first in-frame stop; a circular construct is read
      # across the origin as well.
      def orfs(min_codons: 50)
        %i[plus minus].flat_map { |strand| orfs_on(strand, min_codons) }
                      .sort_by { |feature| [feature.start, feature.stop] }
      end

      # A copy of the construct with the origin moved to +position+, which only
      # a circular construct allows.
      def rotate(position)
        raise FormatError, "a linear construct cannot be rotated" unless circular?

        start = wrap(position)
        text = @sequence.to_s
        moved = @features.map { |feature| shift(feature, -start) }
        self.class.new(text[start..].to_s + text[0...start].to_s, name: @name,
                                                                  circular: true, features: moved)
      end

      # A copy with +features+ added, keeping map order.
      def with_features(added)
        self.class.new(@sequence, name: @name, circular: @circular,
                                  features: (@features + added).sort_by(&:start))
      end

      # A short description for reports and the GUI.
      def to_s_summary
        "#{@name || "construct"}: #{length} bp, #{circular? ? "circular" : "linear"}, " \
          "#{@features.length} feature(s)"
      end

      private

      # A position brought inside the construct, wrapping when it is circular.
      def wrap(position)
        return position if !circular? || length.zero?

        position % length
      end

      # An enzyme from a name or an Enzyme.
      def resolve(entry) = entry.is_a?(Enzyme) ? entry : Enzyme[entry]

      # :call-seq:
      #   sites_of(enzyme) -> array
      #
      # Every site of one enzyme, including sites across the origin and sites
      # on the minus strand. A Type IIS enzyme's site is not palindromic, so a
      # minus-strand site cuts on the other side of itself; its cut positions
      # are mirrored, which is why they are worked out separately.
      def sites_of(enzyme)
        text = @sequence.to_s
        search = circular? ? text + text[0, enzyme.length - 1].to_s : text
        reverse = Sequence.new(enzyme.site).reverse_complement.to_s
        forward = scan_sites(search, enzyme, enzyme.site, :plus)
        return forward if reverse == enzyme.site

        forward + scan_sites(search, enzyme, reverse, :minus)
      end

      # Sites of one enzyme in one orientation.
      def scan_sites(search, enzyme, motif, strand)
        matcher = Enzyme.new(name: enzyme.name, site: motif, cut_top: enzyme.cut_top,
                             cut_bottom: enzyme.cut_bottom, type_iis: enzyme.type_iis?)
        (0..(search.length - enzyme.length)).filter_map do |position|
          next unless matcher.matches?(search, position)

          cuts = cut_positions(enzyme, position, strand)
          next if cuts.nil?

          Site.new(enzyme: enzyme, position: position, top_cut: cuts[0], bottom_cut: cuts[1],
                   strand: strand)
        end
      end

      # The two cut positions of a site, or +nil+ when the enzyme would cut
      # past the end of a linear construct.
      def cut_positions(enzyme, position, strand)
        pair = if strand == :plus
                 [position + enzyme.cut_top, position + enzyme.cut_bottom]
               else
                 [position + enzyme.length - enzyme.cut_bottom,
                  position + enzyme.length - enzyme.cut_top]
               end
        return nil if !circular? && pair.any? { |cut| cut.negative? || cut > length }

        pair.map { |cut| wrap(cut) }
      end

      # The construct as a single fragment, for a digest that found no site.
      def whole_fragment
        blunt = End.new(sequence: "", kind: :blunt, enzyme: nil)
        Fragment.new(sequence: @sequence.to_s, start: 0, stop: length,
                     left: blunt, right: blunt)
      end

      # Fragments of a circular construct: one per cut, the last wrapping round
      # the origin.
      def circular_fragments(cuts)
        cuts.each_with_index.map do |cut, index|
          nxt = cuts[(index + 1) % cuts.length]
          stop = nxt.top_cut
          span = index == cuts.length - 1 ? wrap_span(cut.top_cut, stop) : stop - cut.top_cut
          Fragment.new(sequence: subsequence(cut.top_cut, cut.top_cut + span),
                       start: cut.top_cut, stop: stop,
                       left: end_for(cut), right: end_for(nxt))
        end
      end

      # Fragments of a linear construct, including the two end pieces.
      def linear_fragments(cuts)
        text = @sequence.to_s
        bounds = [0] + cuts.map(&:top_cut) + [length]
        bounds.each_cons(2).map.with_index do |(from, to), index|
          Fragment.new(sequence: text[from...to].to_s, start: from, stop: to,
                       left: index.zero? ? blunt_end : end_for(cuts[index - 1]),
                       right: index == cuts.length ? blunt_end : end_for(cuts[index]))
        end
      end

      # How many bases lie between two positions going forwards round a
      # circular construct.
      def wrap_span(from, to) = ((to - from) % length).zero? ? length : (to - from) % length

      # A blunt end, used for the ends of a linear construct.
      def blunt_end = End.new(sequence: "", kind: :blunt, enzyme: nil)

      # The end a cut leaves, read along the top strand between the two cuts.
      def end_for(cut)
        width = cut.overhang_length
        return End.new(sequence: "", kind: :blunt, enzyme: cut.enzyme) if width.zero?

        low = [cut.top_cut, cut.bottom_cut].min
        End.new(sequence: subsequence(low, low + width),
                kind: cut.enzyme.ends, enzyme: cut.enzyme)
      end

      # Open reading frames on one strand, the longest one per stop codon:
      # an internal ATG in the same frame is the same reading frame, not
      # another one.
      def orfs_on(strand, min_codons)
        text = strand == :plus ? @sequence.to_s : @sequence.reverse_complement.to_s
        search = circular? ? text + text[0, [text.length - 1, 0].max].to_s : text
        longest = {}
        scan_orfs(search, text.length, min_codons) do |from, to|
          next if to - from > text.length

          key = to % [text.length, 1].max
          longest[key] = [from, to] if longest[key].nil? || from < longest[key].first
        end
        longest.values.map { |from, to| orf_feature(strand, from, to, search[from...to]) }
      end

      # Walks one strand and yields the bounds of each open reading frame.
      def scan_orfs(search, limit, min_codons)
        position = 0
        while (start = search.index("ATG", position))
          break if start >= limit

          stop = orf_stop(search, start)
          yield(start, stop) if stop && (stop - start) / 3 >= min_codons
          position = start + 3
        end
      end

      # The end of the open reading frame that starts at +start+, or +nil+ when
      # no in-frame stop follows it.
      def orf_stop(search, start)
        (start...search.length).step(3) do |position|
          codon = search[position, 3]
          break if codon.nil? || codon.length < 3

          return position + 3 if CodonTable.stop?(codon)
        end
        nil
      end

      # One open reading frame as a GenBank feature in plus-strand
      # coordinates. A frame found on the minus strand is mapped back by
      # reflecting its bounds, so the feature's start is always the lower
      # plus-strand coordinate.
      def orf_feature(strand, from, to, text)
        start = strand == :plus ? from : length - to
        IO::Genbank::Feature.new(
          kind: "CDS", start: wrap(start), stop: wrap(start) + (to - from),
          strand: strand,
          qualifiers: { "label" => "ORF #{(to - from) / 3} aa",
                        "translation" => CodonTable.translate(text).chomp("*") }
        )
      end

      # A feature moved by +offset+ bases, wrapping round the origin.
      def shift(feature, offset)
        IO::Genbank::Feature.new(kind: feature.kind, start: wrap(feature.start + offset),
                                 stop: wrap(feature.start + offset) + (feature.stop - feature.start),
                                 strand: feature.strand, qualifiers: feature.qualifiers)
      end
    end
  end
end
