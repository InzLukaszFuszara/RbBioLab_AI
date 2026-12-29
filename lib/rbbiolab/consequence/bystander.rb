# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require_relative "../errors"
require_relative "../codon_table"
require_relative "../consequence"

module RbBioLab
  module Consequence
    # What a base editor's bystander edits do to the protein, classified one by
    # one rather than counted.
    #
    # A base editor design has always been accepted or rejected on its
    # bystanders in this application, but up to now a bystander was a position
    # in a window. Here each one is translated: a synonymous bystander costs
    # nothing, a missense bystander may cost everything, and a nonsense
    # bystander in the same window as the intended edit produces exactly the
    # allele the edit was meant to avoid.
    #
    #   RbBioLab::Consequence::Bystander.classify(cds, edits: [{position: 61, to: "G"}])
    module Bystander
      # How each class is described, and whether it is a reason to reject the
      # design on its own.
      CLASSES = {
        synonymous: { label: "no change to the protein", rejects: false },
        missense: { label: "one residue changed", rejects: false },
        nonsense: { label: "a premature stop introduced", rejects: true },
        stop_lost: { label: "the stop codon removed, so translation reads through",
                     rejects: true },
        start_lost: { label: "the start codon changed", rejects: true }
      }.freeze

      # Said on every answer.
      WINDOW_IS_NOT_A_RATE =
        "An editing window says where a base can be changed, not how often each position is. " \
        "The positions here are the ones in the window; which of them are actually edited, and " \
        "in what combination on the same allele, is read from sequencing of the edited cells. " \
        "A bystander and the intended edit on separate alleles are a different outcome from " \
        "both on one."

      # One edited position and what it did.
      Change = Struct.new(:position, :from, :to, :codon_before, :codon_after, :residue,
                          :residue_before, :residue_after, :kind, :intended, keyword_init: true) do
        # True when this change is a reason to reject the design on its own.
        def rejects? = CLASSES.dig(kind, :rejects) || false

        # How the change is written in a report, e.g. "p.Glu6Val".
        def label
          return "p.#{residue_before}#{residue}= (synonymous)" if kind == :synonymous

          "p.#{residue_before}#{residue}#{residue_after} (#{CLASSES.dig(kind, :label)})"
        end

        # Hash form for reports and the windows.
        def to_h
          { position: position, from: from, to: to, codon_before: codon_before,
            codon_after: codon_after, residue: residue, kind: kind, intended: intended,
            label: label }
        end
      end

      # What a set of edits came to.
      Report = Struct.new(:changes, :protein_before, :protein_after, :notes, keyword_init: true) do
        # The changes that are reasons to reject the design.
        def rejecting = changes.select(&:rejects?)

        # The bystanders, which is every change the user did not ask for.
        def bystanders = changes.reject(&:intended)

        # The bystanders of one class.
        def of_kind(kind) = bystanders.select { |change| change.kind == kind.to_sym }

        # Hash form for reports, +--json+ and the windows.
        def to_h
          { changes: changes.map(&:to_h), rejecting: rejecting.map(&:label),
            counts: CLASSES.keys.to_h { |kind| [kind, of_kind(kind).length] }, notes: notes }
        end
      end

      module_function

      # The classes this module reports.
      def classes = CLASSES.keys

      # :call-seq:
      #   Bystander.classify(cds, edits:, intended: []) -> Report
      #
      # Applies each edit to the coding sequence and says what it did to the
      # protein. +edits+ are Hashes with +:position+, 1-based in the coding
      # sequence, and +:to+, the base it becomes. +intended+ holds the positions
      # the user asked for, so that everything else is reported as a bystander.
      def classify(cds, edits:, intended: [])
        text = cds.to_s.upcase.gsub(/[^ACGTN]/, "")
        raise ValidationError, "an allele needs a coding sequence" if text.empty?

        wanted = Array(intended).map(&:to_i)
        edited = apply(text, edits)
        Report.new(changes: Array(edits).map { |edit| change_for(text, edit, wanted) },
                   protein_before: CodonTable.translate(text),
                   protein_after: CodonTable.translate(edited),
                   notes: notes_for(Array(edits).map { |edit| change_for(text, edit, wanted) }))
      end

      # The coding sequence with every edit applied.
      def apply(text, edits)
        Array(edits).each_with_object(text.dup) do |edit, bases|
          index = edit[:position].to_i - 1
          raise ValidationError, "position #{edit[:position]} is outside the sequence" unless
            index >= 0 && index < bases.length

          bases[index] = edit[:to].to_s.upcase
        end
      end

      # One edit, classified.
      def change_for(text, edit, wanted)
        index = edit[:position].to_i - 1
        codon_index = index / 3
        before = text[codon_index * 3, 3].to_s
        after = before.dup
        after[index % 3] = edit[:to].to_s.upcase
        Change.new(position: edit[:position].to_i, from: text[index], to: edit[:to].to_s.upcase,
                   codon_before: before, codon_after: after, residue: codon_index + 1,
                   residue_before: CodonTable.amino_acid(before) || "X",
                   residue_after: CodonTable.amino_acid(after) || "X",
                   kind: kind_for(before, after, codon_index),
                   intended: wanted.include?(edit[:position].to_i))
      end

      # Which class an edit falls in.
      def kind_for(before, after, codon_index)
        from = CodonTable.amino_acid(before)
        to = CodonTable.amino_acid(after)
        return :start_lost if codon_index.zero? && before == "ATG" && after != "ATG"
        return :stop_lost if CodonTable.stop?(before) && !CodonTable.stop?(after)
        return :nonsense if CodonTable.stop?(after) && !CodonTable.stop?(before)
        return :synonymous if from == to

        :missense
      end

      # What the designer has to be told.
      def notes_for(changes)
        notes = [WINDOW_IS_NOT_A_RATE]
        rejecting = changes.select(&:rejects?).reject(&:intended)
        unless rejecting.empty?
          notes << "#{rejecting.length} bystander(s) would be reasons to reject this design on " \
                   "their own: #{rejecting.map(&:label).join("; ")}."
        end
        silent = changes.count { |change| change.kind == :synonymous && !change.intended }
        if silent.positive?
          notes << "#{silent} bystander(s) change no residue. They still change the sequence, " \
                   "so a primer, a guide or a splicing signal that overlaps them is affected."
        end
        notes
      end

      private_class_method :apply, :kind_for, :notes_for
    end
  end
end
