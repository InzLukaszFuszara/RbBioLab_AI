# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require_relative "../errors"

module RbBioLab
  module Splicing
    # The arithmetic of leaving exons out.
    #
    #   plan = RbBioLab::Splicing::Skipping.plan([109, 233, 118], skip: [2])
    #   plan.reads_through?   # => false
    #
    # A patient's deletion removes whole exons from the gene; what decides
    # whether any protein is made is whether the exons that remain still add up
    # to a multiple of three. Where they do not, taking one more exon out can
    # put the reading frame back, which is the principle behind exon skipping
    # and behind editing a splice site on purpose. The sums are small and the
    # mistake is easy: an exon of 233 bases shifts the frame by two, and two
    # shifts in the same direction come back to zero.
    #
    # This class does the sums and says what they mean, in exon lengths the
    # user gives from the annotation of the transcript they are working on. It
    # does not fetch exon lengths, and it does not say that skipping happens:
    # an antisense oligonucleotide or an edited splice site is a treatment
    # whose effect is measured on RNA, never calculated.
    class Skipping
      # What a reader is owed with every answer of this kind.
      STANDING_NOTES = [
        "The frame reading through is not a working protein. An internally shortened protein " \
        "may fold, localise and work, or may not, and the published Duchenne work rests on " \
        "patients who make such a protein and have a milder disease, not on the arithmetic.",
        "Whether an exon is skipped is measured on RNA from the treated cells. Nothing here " \
        "is an efficiency, a share of transcripts or a dose.",
        "The lengths are the ones given here. A transcript with another first exon, or with " \
        "an exon of another length in this tissue, gives another answer."
      ].freeze

      # One exon as this class sees it.
      Exon = Struct.new(:number, :bases, :state, keyword_init: true) do
        # [Integer] the exon's length in bases, under the name the reports use.
        alias_method :length, :bases

        # [String] a line a window can print.
        def sentence
          "exon #{number}: #{bases} b, #{bases % 3} base#{"s" unless bases % 3 == 1} of frame, " \
            "#{state}"
        end

        # Hash form for reports, the CLI and the GUI.
        def to_h = { number: number, length: bases, state: state, shift: bases % 3 }
      end

      # What one set of exons adds up to.
      class Plan
        # [Array<Exon>] every exon given, in order, with what became of it.
        attr_reader :exons
        # [Integer] bases in the exons that remain.
        attr_reader :kept
        # [Integer] bases in the exons left out.
        attr_reader :removed
        # [Array<String>] the junctions the remaining exons form.
        attr_reader :junctions
        # [Array<String>] what this answer does not settle.
        attr_reader :notes

        # :call-seq:
        #   Plan.new(exons:, kept:, removed:, junctions:, notes:) -> plan
        #
        # Holds one set of sums. Skipping.plan works them out and makes these.
        def initialize(exons:, kept:, removed:, junctions:, notes:)
          @exons = exons
          @kept = kept
          @removed = removed
          @junctions = junctions
          @notes = notes
        end

        # True when the exons left out are a whole number of codons, so the
        # exons after them are read in the frame they were read in before. This
        # is the question, and it depends only on what was removed: where the
        # range of exons given happens to start does not come into it.
        def reads_through? = (removed % 3).zero?

        # [Integer] how far what is left out shifts the frame, in bases.
        def shift = removed % 3

        # [String] a title a window can print.
        def summary
          state = if reads_through?
                    "the exons left out are a whole number of codons, so the frame reads through"
                  else
                    "the exons left out shift the frame by #{shift} base#{"s" unless shift == 1}"
                  end
          "#{removed} b left out of #{removed + kept} b in #{exons.length} exons: #{state}"
        end
      end

      class << self
        # :call-seq:
        #   Skipping.plan(lengths, missing: [], skip: [], first: 1) -> Plan
        #
        # The sums for a transcript whose exons are +lengths+, in order,
        # numbered from +first+. +missing+ are the exons a deletion has already
        # taken out, +skip+ the ones a treatment would take out as well; both
        # are exon numbers, not indices, and the two are separated because one
        # is the patient's genotype and the other is the plan.
        def plan(lengths, missing: [], skip: [], first: 1)
          sizes = Array(lengths).map { |value| Integer(value) }
          raise Error, "give the length of each exon, in order" if sizes.empty?
          raise Error, "an exon cannot be #{sizes.min} bases long" unless sizes.all?(&:positive?)

          gone = numbers(missing, sizes, first, "missing")
          skipped = numbers(skip, sizes, first, "skipped") - gone
          exons = describe(sizes, first, gone, skipped)
          build(exons)
        end

        private

        # Exon numbers checked against the lengths given.
        def numbers(values, sizes, first, what)
          Array(values).map do |value|
            number = Integer(value)
            unless number >= first && number < first + sizes.length
              raise Error, "exon #{number} is not among the #{sizes.length} exons given, so it " \
                           "cannot be #{what}"
            end

            number
          end.uniq
        end

        # Each exon with what became of it.
        def describe(sizes, first, gone, skipped)
          sizes.each_with_index.map do |length, index|
            number = first + index
            state = if gone.include?(number) then :missing
                    elsif skipped.include?(number) then :skipped
                    else :kept
                    end
            Exon.new(number: number, bases: length, state: state)
          end
        end

        # The sums, and the junctions the remaining exons form.
        def build(exons)
          kept = exons.select { |exon| exon.state == :kept }
          junctions = kept.each_cons(2).filter_map do |left, right|
            next if right.number == left.number + 1

            "exon #{left.number} joins exon #{right.number}, " \
              "#{right.number - left.number - 1} exon(s) between them gone"
          end
          Plan.new(exons: exons, kept: kept.sum(&:length),
                   removed: exons.reject { |e| e.state == :kept }.sum(&:length),
                   junctions: junctions, notes: STANDING_NOTES)
        end
      end
    end
  end
end
