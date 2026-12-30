# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require_relative "../errors"
require_relative "../sequence"
require_relative "../design/guide_finder"
require_relative "../design/nuclease"

module RbBioLab
  module Crop
    # Two guides that cut the same locus, and the piece between them.
    #
    # A knockout can be made by taking a defined piece of the gene out rather
    # than by hoping for a frameshift: two guides cut, the fragment between the
    # cuts is lost, and the ends are joined. The published transgene-free
    # powdery-mildew tomato was made this way, and what the authors then had to
    # show was the size of the deletion and the sequence of the junction.
    #
    #   plan = RbBioLab::Crop::Excision.plan(left, right, sequence: locus)
    #   plan.deleted          # => 48
    #   plan.junction         # => "…ACGT|TGCA…"
    #
    # The geometry is the whole of what this answers. A deletion of the size
    # given here is what two blunt cuts and a clean join would leave; a real
    # repair also inverts the fragment, keeps it, or chews the ends back, and
    # all three are listed as outcomes to screen for rather than ruled out.
    # No rate, no efficiency and no promise that the larger allele is the one
    # that will be recovered.
    class Excision
      # One excision plan.
      class Plan
        # [Design::Guide] the guide whose cut is further 5' on the forward strand.
        attr_reader :left
        # [Design::Guide] the guide whose cut is further 3'.
        attr_reader :right
        # [Integer] forward-strand position of the 5' cut.
        attr_reader :left_cut
        # [Integer] forward-strand position of the 3' cut.
        attr_reader :right_cut
        # [String] the bases that would be lost.
        attr_reader :fragment
        # [String] the sequence around the join, with the join marked.
        attr_reader :junction
        # [Array<String>] every other outcome of the same pair of cuts.
        attr_reader :outcomes
        # [Array<String>] what this plan does not settle.
        attr_reader :notes

        # :call-seq:
        #   Plan.new(left:, right:, left_cut:, right_cut:, fragment:, junction:,
        #            outcomes:, notes:) -> plan
        #
        # Builds one excision plan. Excision.plan works the geometry out and
        # makes these.
        def initialize(left:, right:, left_cut:, right_cut:, fragment:, junction:,
                       outcomes:, notes:)
          @left = left
          @right = right
          @left_cut = left_cut
          @right_cut = right_cut
          @fragment = fragment.freeze
          @junction = junction.freeze
          @outcomes = outcomes.map(&:freeze).freeze
          @notes = notes.map(&:freeze).freeze
          freeze
        end

        # How many bases the clean join would remove.
        def deleted = @right_cut - @left_cut

        # How far apart the two protospacers are, which is what a paper reports
        # when it says two guides were placed "n bp apart".
        def spacing = @right.start - @left.stop

        # True when the two guides are on opposite strands, the arrangement the
        # published tomato deletion used.
        def opposite_strands? = @left.strand != @right.strand

        # Whether the deletion removes a whole number of codons, which decides
        # whether a coding deletion is in frame.
        def in_frame? = (deleted % 3).zero?

        # The headline of the plan.
        def summary
          "#{deleted} bp removed between cuts at #{@left_cut} and #{@right_cut}" \
            "#{in_frame? ? ", a whole number of codons" : ", a frameshift if it is in coding sequence"}"
        end

        # The plan as a Hash.
        def to_h
          { left: @left.to_h, right: @right.to_h, left_cut: @left_cut, right_cut: @right_cut,
            deleted: deleted, spacing: spacing, in_frame: in_frame?,
            opposite_strands: opposite_strands?, junction: @junction,
            outcomes: @outcomes, notes: @notes }
        end
      end

      # What a pair of cuts does besides the deletion that was asked for.
      OUTCOMES = [
        "The fragment is re-joined in the opposite orientation: an inversion of the " \
        "same size, which an amplicon of the right length does not distinguish from " \
        "the wild type.",
        "One cut repairs and the other does not: a short indel at one site only, and " \
        "no deletion.",
        "The ends are chewed back before they join: a deletion larger than the window, " \
        "running into sequence that was not meant to be removed.",
        "The fragment is retained: an insertion at either junction."
      ].freeze

      # The sentences every plan carries.
      STANDING_NOTES = [
        "The size here is geometry, not a measurement: it is what two cuts and a clean " \
        "join would leave.",
        "No rate is given. How often the deletion allele is recovered depends on the " \
        "organism, the delivery and the screen.",
        "Sequence the junction. An amplicon of the expected length is consistent with " \
        "the deletion and also with an inversion of the same fragment."
      ].freeze

      # How many bases of context the junction is shown with.
      JUNCTION_CONTEXT = 12

      class << self
        # :call-seq:
        #   Excision.plan(left, right, sequence:) -> Plan
        #
        # Plans the excision between two guides on the same sequence. The guides
        # may be given in either order; the one that cuts further 5' becomes the
        # left guide. Raises ArgumentError when the two cut at the same place,
        # because a pair of guides that cut together excises nothing.
        def plan(left, right, sequence:)
          text = sequence.to_s.upcase
          first, second = [left, right].sort_by(&:cut_site)
          left_cut = first.cut_site
          right_cut = second.cut_site
          raise ArgumentError, "both guides cut at #{left_cut}: nothing lies between them" if
            left_cut == right_cut

          Plan.new(left: first, right: second, left_cut: left_cut, right_cut: right_cut,
                   fragment: text[left_cut...right_cut].to_s,
                   junction: junction(text, left_cut, right_cut),
                   outcomes: OUTCOMES, notes: STANDING_NOTES)
        end

        # :call-seq:
        #   Excision.pairs(sequence, nuclease: :SpCas9, between: 20..100, within: nil) -> array
        #
        # Every pair of candidate guides on +sequence+ whose cut sites lie
        # +between+ bases apart, nearest spacing first. This is how a window
        # offers a user a deletion of about the size they asked for.
        #
        # +within+ confines both cuts to a region of the sequence, which is
        # what makes the answer usable: the smallest pair in a whole locus is
        # usually in an intron, and the deletion that does something is the one
        # in the exon the user is aiming at.
        def pairs(sequence, nuclease: :SpCas9, between: 20..100, within: nil)
          guides = Design::GuideFinder.new.candidates(sequence, nuclease: nuclease)
          guides = guides.select { |guide| within.cover?(guide.cut_site) } if within
          found = guides.combination(2).filter_map do |one, other|
            first, second = [one, other].sort_by(&:cut_site)
            distance = second.cut_site - first.cut_site
            next unless between.cover?(distance)

            { left: first, right: second, deleted: distance }
          end
          found.sort_by { |pair| pair[:deleted] }
        end

        private

        # The join as the user would read it on a gel's sequence trace.
        def junction(text, left_cut, right_cut)
          before = text[[left_cut - JUNCTION_CONTEXT, 0].max...left_cut].to_s
          after = text[right_cut, JUNCTION_CONTEXT].to_s
          "#{before}|#{after}"
        end
      end
    end
  end
end
