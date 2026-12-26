# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require_relative "../sequence"
require_relative "nuclease"

module RbBioLab
  module Design
    # One guide-RNA candidate: a protospacer found in a reference sequence, with
    # the PAM it was found next to and the geometry of the cut it would make.
    #
    # +start+ and +stop+ are **0-based half-open coordinates of the protospacer
    # in the plus strand of the reference**, whatever strand the guide is on, so
    # that candidates from both strands sort and render in one coordinate system.
    #
    #   guide = finder.candidates(seq, nuclease: :SpCas9).first
    #   guide.spacer.to_s   # => "GTTGGCCAATCTACTCCCAG"
    #   guide.strand        # => :plus
    #   guide.cut_site      # => 41
    #
    class Guide
      # [Sequence] the protospacer, in the orientation the guide RNA has.
      attr_reader :spacer
      # [String] the PAM bases, in the guide's orientation.
      attr_reader :pam
      # [Integer] 0-based start of the protospacer on the reference plus strand.
      attr_reader :start
      # [Integer] 0-based half-open end of the protospacer on the plus strand.
      attr_reader :stop
      # [Symbol] +:plus+ or +:minus+.
      attr_reader :strand
      # [Nuclease] the system this candidate was designed for.
      attr_reader :nuclease
      # [String, nil] identifier of the reference sequence.
      attr_reader :reference_id

      # :call-seq:
      #   Guide.new(spacer:, pam:, start:, stop:, strand:, nuclease:) -> guide
      #
      # Builds an immutable candidate. GuideFinder#candidates is the usual way
      # to obtain one.
      def initialize(spacer:, pam:, start:, stop:, strand:, nuclease:, reference_id: nil)
        @spacer = spacer.is_a?(Sequence) ? spacer : Sequence.new(spacer)
        @pam = pam.to_s.upcase.freeze
        @start = Integer(start)
        @stop = Integer(stop)
        @strand = strand
        @nuclease = nuclease.is_a?(Nuclease) ? nuclease : Nuclease[nuclease]
        @reference_id = reference_id&.freeze
        freeze
      end

      # Length of the protospacer.
      def length = @spacer.length

      # GC fraction of the protospacer.
      def gc_content = @spacer.gc_content

      # :call-seq:
      #   cut_site -> integer
      #
      # 0-based position on the reference plus strand immediately 3' of the cut,
      # derived from the nuclease's PAM side and cut offset. For a staggered
      # cutter this is the position on the strand the nuclease cuts first; the
      # overhang is reported by #overhang.
      def cut_site
        if @nuclease.pam_side == :three_prime
          @strand == :plus ? @stop + @nuclease.cut_offset : @start - @nuclease.cut_offset
        else
          @strand == :plus ? @start + @nuclease.cut_offset : @stop - @nuclease.cut_offset
        end
      end

      # :call-seq:
      #   protospacer_range -> range
      #
      # The protospacer as a 0-based half-open range on the reference plus
      # strand, whatever strand the guide is on.
      def protospacer_range = @start...@stop

      # :call-seq:
      #   pam_range -> range
      #
      # The PAM as a 0-based half-open range on the reference plus strand,
      # derived from the nuclease's PAM side and the guide's strand.
      def pam_range
        width = @nuclease.pam_length
        after = (@nuclease.pam_side == :three_prime) == (@strand == :plus)
        after ? (@stop...(@stop + width)) : ((@start - width)...@start)
      end

      # :call-seq:
      #   seed_range -> range
      #
      # The seed region — the 12 PAM-proximal protospacer bases — as a 0-based
      # half-open range on the reference plus strand. A mismatch here, including
      # one the patient carries, is the most likely reason a guide does not cut.
      def seed_range
        width = [12, length].min
        pam_after = (@nuclease.pam_side == :three_prime) == (@strand == :plus)
        pam_after ? ((@stop - width)...@stop) : (@start...(@start + width))
      end

      # Length of the 5' overhang a staggered cutter leaves, 0 for a blunt cutter.
      def overhang = @nuclease.ends == :staggered ? 5 : 0

      # True when the protospacer starts with G, which U6 transcription prefers.
      def u6_friendly? = @spacer.to_s.start_with?("G")

      # True when the protospacer contains a run of four or more T, which
      # terminates Pol III transcription.
      def poly_t? = @spacer.to_s.include?("TTTT")

      # The seed region: the 12 PAM-proximal bases, where a mismatch is most
      # likely to abolish cleavage.
      def seed
        text = @spacer.to_s
        @nuclease.pam_side == :three_prime ? text[-12..] : text[0, 12]
      end

      # A stable identifier for reports and the GUI, e.g.
      # <tt>"SpCas9:chr11:+:5225456"</tt>.
      def label
        sign = @strand == :plus ? "+" : "-"
        "#{@nuclease.name}:#{@reference_id || "ref"}:#{sign}:#{@start}"
      end

      # Hash form used by the CLI, the JSON project store and reports.
      def to_h
        {
          label: label, spacer: @spacer.to_s, pam: @pam, strand: @strand,
          start: @start, stop: @stop, cut_site: cut_site,
          gc_content: gc_content.round(4), nuclease: @nuclease.name.to_s
        }
      end

      # Candidates are equal when the same nuclease found the same protospacer
      # at the same place on the same strand.
      def ==(other)
        other.is_a?(Guide) && other.start == @start && other.stop == @stop &&
          other.strand == @strand && other.nuclease.name == @nuclease.name
      end
      alias eql? ==

      # Hash over the identity used by #==.
      def hash = [@start, @stop, @strand, @nuclease.name].hash

      # Short inspection string.
      def inspect
        "#<RbBioLab::Design::Guide #{label} #{@spacer}|#{@pam}>"
      end
    end
  end
end
