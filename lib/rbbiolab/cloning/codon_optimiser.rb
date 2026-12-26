# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require_relative "../errors"
require_relative "../sequence"
require_relative "../codon_table"
require_relative "../cloning"
require_relative "enzyme"

module RbBioLab
  module Cloning
    # Rewrites a coding sequence without changing the protein: towards human
    # codon usage, away from unwanted restriction sites, and away from the GC
    # extremes and the long repeats that make synthesis fail.
    #
    #   result = RbBioLab::Cloning::CodonOptimiser.optimise(cds, avoid: %i[BsaI EcoRI])
    #   result.sequence              # the rewritten coding sequence
    #   result.protein_unchanged?    # => true
    #   result.changes.length        # how many codons moved
    #
    # The protein is the invariant: every step checks the translation and a
    # rewrite that would change it is rejected rather than reported. Where no
    # synonymous codon removes an unwanted site, the result says so instead of
    # quietly leaving it.
    module CodonOptimiser
      # One codon that was rewritten.
      Change = Struct.new(:index, :from, :to, :reason, keyword_init: true) do
        # 0-based position of the codon's first base in the coding sequence.
        def position = index * 3
      end

      # The outcome of an optimisation.
      Result = Struct.new(:sequence, :protein, :changes, :remaining_sites, :gc_content,
                          :warnings, keyword_init: true) do
        # True when the rewritten sequence encodes the protein it started from.
        def protein_unchanged? = CodonTable.translate(sequence.to_s) == protein

        # How many codons were rewritten.
        def change_count = changes.length
      end

      # The GC window synthesis vendors ask for over a whole sequence.
      GC_WINDOW = (0.35..0.65)

      # Window size, in bases, that vendors score GC content over.
      GC_WINDOW_SIZE = 50

      # The longest run of one base that most synthesis routes tolerate.
      MAX_HOMOPOLYMER = 8

      module_function

      # :call-seq:
      #   optimise(cds, avoid: [], usage: :human, keep: []) -> result
      #
      # Rewrites +cds+, which must be whole codons. +avoid+ names restriction
      # enzymes whose sites must not appear; +keep+ names codon indices that
      # must not be touched, so a deliberate rare codon or a ribosome pause
      # site survives. +usage+ is +:human+ for the shipped table, or a Hash of
      # codon to frequency for another organism.
      def optimise(cds, avoid: [], usage: :human, keep: [])
        text = cds.to_s.upcase
        raise SequenceError, "a coding sequence must be whole codons" unless (text.length % 3).zero?

        protein = CodonTable.translate(text)
        table = usage == :human ? CodonTable::HUMAN_USAGE : usage
        enzymes = avoid.map { |entry| entry.is_a?(Enzyme) ? entry : Enzyme[entry] }
        run(text, protein, table, enzymes, Array(keep))
      end

      # :call-seq:
      #   remove_sites(cds, enzymes) -> result
      #
      # Removes restriction sites without otherwise changing codon choice: the
      # conservative pass, for a sequence that is already optimised or that
      # came from a vendor.
      def remove_sites(cds, enzymes)
        optimise(cds, avoid: enzymes, usage: {})
      end

      # The optimisation itself: usage first, then sites, then the runs and the
      # GC windows that synthesis trips over.
      def run(text, protein, table, enzymes, keep)
        codons = CodonTable.codons(text)
        changes = []
        codons = prefer_usage(codons, table, keep, changes)
        codons = clear_sites(codons, enzymes, keep, changes)
        codons = soften_runs(codons, keep, changes)
        result_for(codons, protein, changes, enzymes)
      end

      # Moves each codon to the most used synonym, leaving +keep+ alone.
      def prefer_usage(codons, table, keep, changes)
        return codons if table.empty?

        codons.each_with_index.map do |codon, index|
          best = best_synonym(codon, table)
          next codon if keep.include?(index) || best == codon

          changes << Change.new(index: index, from: codon, to: best, reason: :usage)
          best
        end
      end

      # The most used synonym of +codon+ under +table+.
      def best_synonym(codon, table)
        amino = CodonTable.amino_acid(codon)
        return codon if amino.nil?

        CodonTable::BY_AMINO_ACID.fetch(amino).max_by { |option| table.fetch(option, 0.0) }
      end

      # Rewrites codons until no unwanted site is left that a synonym can
      # remove.
      def clear_sites(codons, enzymes, keep, changes)
        enzymes.each do |enzyme|
          loop do
            position = first_site(codons.join, enzyme)
            break if position.nil?

            index = choose_codon(codons, position, enzyme, keep)
            break if index.nil?

            replacement = site_free_synonym(codons, index, enzyme)
            break if replacement.nil?

            changes << Change.new(index: index, from: codons[index], to: replacement,
                                  reason: :restriction_site)
            codons[index] = replacement
          end
        end
        codons
      end

      # The first position of +enzyme+'s site in +text+, or +nil+.
      def first_site(text, enzyme)
        (0..(text.length - enzyme.length)).find { |position| enzyme.matches?(text, position) }
      end

      # Which codon of the site to rewrite: the last one that may be touched,
      # because rewriting late keeps the sequence's 5' end stable.
      def choose_codon(codons, position, enzyme, keep)
        first = position / 3
        last = (position + enzyme.length - 1) / 3
        (first..last).to_a.reverse.find { |index| !keep.include?(index) && codons[index] }
      end

      # A synonym for the codon at +index+ that removes the site, or +nil+ when
      # every synonym leaves it in place.
      def site_free_synonym(codons, index, enzyme)
        CodonTable.synonyms(codons[index]).find do |option|
          trial = codons.dup
          trial[index] = option
          first_site(trial.join, enzyme).nil?
        end
      end

      # Breaks up homopolymer runs with a synonymous codon where one exists.
      def soften_runs(codons, keep, changes)
        codons.each_index do |index|
          next if keep.include?(index)
          next unless run_at?(codons.join, index)

          option = CodonTable.synonyms(codons[index]).find do |candidate|
            trial = codons.dup
            trial[index] = candidate
            !run_at?(trial.join, index)
          end
          next if option.nil?

          changes << Change.new(index: index, from: codons[index], to: option, reason: :homopolymer)
          codons[index] = option
        end
        codons
      end

      # Whether a run longer than MAX_HOMOPOLYMER covers the codon at +index+.
      def run_at?(text, index)
        window = text[[(index * 3) - MAX_HOMOPOLYMER, 0].max, MAX_HOMOPOLYMER * 3].to_s
        Sequence.new(window).longest_homopolymer > MAX_HOMOPOLYMER
      end

      # Assembles the result, including what could not be fixed.
      def result_for(codons, protein, changes, enzymes)
        text = codons.join
        remaining = enzymes.reject { |enzyme| first_site(text, enzyme).nil? }.map(&:name)
        sequence = Sequence.new(text)
        Result.new(sequence: sequence, protein: protein, changes: changes,
                   remaining_sites: remaining, gc_content: sequence.gc_content,
                   warnings: warnings_for(sequence, protein, remaining))
      end

      # What a human has to look at before the sequence is ordered.
      def warnings_for(sequence, protein, remaining)
        list = []
        if CodonTable.translate(sequence.to_s) != protein
          list << "the rewrite changed the protein, which is a bug; the sequence must not be used"
        end
        remaining.each do |name|
          list << "no synonymous codon removes the #{name} site, so it is still there"
        end
        gc = sequence.gc_content
        unless GC_WINDOW.cover?(gc)
          list << "the sequence is #{(gc * 100).round} % GC, outside the " \
                  "#{(GC_WINDOW.first * 100).round}–#{(GC_WINDOW.last * 100).round} % " \
                  "window synthesis vendors ask for"
        end
        list.concat(window_warnings(sequence))
        list
      end

      # GC windows and long runs that a vendor will flag.
      def window_warnings(sequence)
        text = sequence.to_s
        extremes = (0..([text.length - GC_WINDOW_SIZE, 0].max)).step(GC_WINDOW_SIZE).reject do |start|
          GC_WINDOW.cover?(Sequence.new(text[start, GC_WINDOW_SIZE].to_s).gc_content)
        end
        list = []
        unless extremes.empty?
          list << "#{extremes.length} window(s) of #{GC_WINDOW_SIZE} bases fall outside the " \
                  "GC window, the first at base #{extremes.first + 1}"
        end
        run = sequence.longest_homopolymer
        if run > MAX_HOMOPOLYMER
          list << "a run of #{run} identical bases is left, which synthesis may fail on"
        end
        list
      end
    end
  end
end
