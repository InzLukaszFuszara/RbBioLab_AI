# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require_relative "../errors"
require_relative "../sequence"
require_relative "../design/nuclease"

module RbBioLab
  module Crop
    # One spacer against every copy of a gene.
    #
    # In an allopolyploid a gene is several genes. Bread wheat carries an A, a B
    # and a D copy of _MLO_, and the published powdery-mildew resistance needed
    # all three knocked out; a design checked against one copy answers for one
    # third of the locus. This class takes a spacer and the copies the user has
    # open, and says, copy by copy, whether that spacer would be cut there.
    #
    #   report = RbBioLab::Crop::Homoeologs.compare(
    #     "CAAGCGGCACAAGAACGCGC",
    #     copies: { "A" => a_sequence, "B" => b_sequence, "D" => d_sequence }
    #   )
    #   report.complete?        # => true
    #   report.missed           # => []
    #
    # What it deliberately does not do:
    #
    # * It does not say the copies it was not given do not exist. A copy absent
    #   from the sequences handed in is reported as *not examined*, because the
    #   difference between "there is no fourth copy" and "you did not open the
    #   fourth copy" is the difference between a knockout and a surprise.
    # * It gives no editing efficiency. Whether a cut happens in a plant depends
    #   on delivery, chromatin and the plant, none of which is in a spacer.
    class Homoeologs
      # One copy's answer.
      class Match
        # [String] the copy's label, e.g. "A" or "5A".
        attr_reader :copy
        # [Symbol] +:cuts+, +:mismatched+, +:no_pam+ or +:absent+.
        attr_reader :verdict
        # [Integer, nil] how many bases of the spacer differ at the best site.
        attr_reader :mismatches
        # [Integer, nil] where the protospacer starts, 0-based.
        attr_reader :position
        # [Symbol, nil] +:plus+ or +:minus+.
        attr_reader :strand
        # [String, nil] the bases found where the PAM must be.
        attr_reader :pam
        # [String, nil] the protospacer as it is in this copy.
        attr_reader :protospacer

        # :call-seq:
        #   Match.new(copy:, verdict:, mismatches: nil, position: nil, strand: nil,
        #             pam: nil, protospacer: nil) -> match
        #
        # Builds one copy's answer. Homoeologs.compare makes these; a caller
        # rarely needs to.
        def initialize(copy:, verdict:, mismatches: nil, position: nil, strand: nil,
                       pam: nil, protospacer: nil)
          @copy = copy.freeze
          @verdict = verdict
          @mismatches = mismatches
          @position = position
          @strand = strand
          @pam = pam&.freeze
          @protospacer = protospacer&.freeze
          freeze
        end

        # True when the spacer with its PAM is present in this copy exactly.
        def cuts? = @verdict == :cuts

        # The sentence this copy contributes to the report.
        def sentence
          case @verdict
          when :cuts
            "#{@copy}: exact match at #{@position} on the #{@strand} strand, PAM #{@pam}"
          when :mismatched
            "#{@copy}: #{@mismatches} mismatch#{"es" unless @mismatches == 1} at the best site " \
            "(#{@position}, #{@strand}, PAM #{@pam}) — #{@protospacer}"
          when :no_pam
            "#{@copy}: the spacer is present at #{@position} but the PAM is #{@pam}, " \
            "which this nuclease does not read"
          else
            "#{@copy}: no site within the mismatch limit — not examined further"
          end
        end

        # The entry as a Hash.
        def to_h
          { copy: @copy, verdict: @verdict, mismatches: @mismatches, position: @position,
            strand: @strand, pam: @pam, protospacer: @protospacer }
        end
      end

      # What one spacer does across the copies.
      class Report
        # [String] the spacer examined.
        attr_reader :spacer
        # [Design::Nuclease] the nuclease whose PAM was required.
        attr_reader :nuclease
        # [Array<Match>] one entry per copy, in the order they were given.
        attr_reader :matches
        # [Array<String>] what this answer does not settle.
        attr_reader :notes

        # :call-seq:
        #   Report.new(spacer:, nuclease:, matches:, notes: []) -> report
        #
        # Builds the answer for one spacer across the copies it was compared
        # against, in the order they were given.
        def initialize(spacer:, nuclease:, matches:, notes: [])
          @spacer = spacer.freeze
          @nuclease = nuclease
          @matches = matches.freeze
          @notes = notes.map(&:freeze).freeze
          freeze
        end

        # Copies this spacer cuts.
        def cut = @matches.select(&:cuts?)

        # Copies it would not cut, which is the answer the user came for.
        def missed = @matches.reject(&:cuts?)

        # True when every copy given is cut exactly.
        def complete? = !@matches.empty? && @matches.all?(&:cuts?)

        # The headline: how many copies of how many.
        def summary
          "#{@spacer}: cuts #{cut.length} of #{@matches.length} " \
            "cop#{@matches.length == 1 ? "y" : "ies"}"
        end

        # The report as a Hash.
        def to_h
          { spacer: @spacer, nuclease: @nuclease.name, complete: complete?,
            matches: @matches.map(&:to_h), notes: @notes }
        end
      end

      # The sentences every report carries, whatever it found.
      STANDING_NOTES = [
        "A copy that was not handed in is not a copy that does not exist: this answers " \
        "only for the sequences given.",
        "No editing efficiency is given here. Whether a matched site is cut in a plant " \
        "depends on delivery, chromatin and the plant.",
        "A mismatched copy can still be cut, and an exact copy can still fail; the " \
        "mismatch count is a reason to check a copy in the plant, not a prediction."
      ].freeze

      class << self
        # :call-seq:
        #   Homoeologs.compare(spacer, copies:, nuclease: :SpCas9, max_mismatches: 5) -> Report
        #
        # Compares one spacer against each named copy. +copies+ maps a label to a
        # Sequence or a String. Raises ArgumentError when no copy is given,
        # because a comparison across nothing would answer "complete".
        def compare(spacer, copies:, nuclease: :SpCas9, max_mismatches: 5)
          text = spacer.to_s.upcase
          raise ArgumentError, "give at least one copy to compare against" if copies.nil? || copies.empty?
          raise ArgumentError, "the spacer is empty" if text.empty?

          enzyme = Design::Nuclease[nuclease]
          matches = copies.map do |label, sequence|
            best(label.to_s, text, sequence.to_s.upcase, enzyme, Integer(max_mismatches))
          end
          Report.new(spacer: text, nuclease: enzyme, matches: matches, notes: STANDING_NOTES)
        end

        private

        # The best site for +spacer+ in one copy, on either strand.
        def best(label, spacer, text, enzyme, max_mismatches)
          candidates = [sites(spacer, text, enzyme, :plus, text.length),
                        sites(spacer, Sequence.new(text).reverse_complement.to_s, enzyme,
                              :minus, text.length)].flatten.compact
          ranked = candidates.min_by { |site| [site[:mismatches], site[:pam_ok] ? 0 : 1] }
          return Match.new(copy: label, verdict: :absent) if ranked.nil? ||
                                                             ranked[:mismatches] > max_mismatches

          verdict = if !ranked[:pam_ok] then :no_pam
                    elsif ranked[:mismatches].zero? then :cuts
                    else :mismatched
                    end
          Match.new(copy: label, verdict: verdict, mismatches: ranked[:mismatches],
                    position: ranked[:position], strand: ranked[:strand], pam: ranked[:pam],
                    protospacer: ranked[:protospacer])
        end

        # Every window of the copy, scored against the spacer. The scan is a
        # plain sliding window: a homoeolog is a few kilobases, so the native
        # scanner's indexing would cost more than it saves, and a window must
        # answer while the user is looking at it.
        #
        # +position+ is always counted on the forward strand of the copy that
        # was handed in, whichever strand the site is on, so that two copies'
        # answers can be put side by side.
        def sites(spacer, text, enzyme, strand, forward_length)
          length = spacer.length
          pam_length = enzyme.pam_length
          limit = text.length - length - pam_length
          return [] if limit.negative?

          (0..limit).map do |index|
            protospacer = text[index, length]
            pam = text[index + length, pam_length]
            position = strand == :plus ? index : forward_length - index - length
            { position: position, strand: strand, protospacer: protospacer, pam: pam,
              pam_ok: enzyme.pam_matches?(pam),
              mismatches: mismatches(spacer, protospacer) }
          end
        end

        # How many bases differ between two equal-length strings.
        def mismatches(one, other)
          one.each_char.with_index.count { |base, index| base != other[index] }
        end
      end
    end
  end
end
