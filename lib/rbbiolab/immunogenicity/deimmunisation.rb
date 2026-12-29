# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require_relative "../errors"
require_relative "../evidence"
require_relative "../immunogenicity"
require_relative "../effector/properties"

module RbBioLab
  module Immunogenicity
    # Removing a T-cell epitope from a protein without breaking the protein.
    #
    # Deimmunisation is a substitution inside the epitope that stops it binding
    # the groove. The trap is obvious once stated and easy to walk into: the
    # residues that anchor a peptide in an MHC groove are often the residues
    # that hold the protein together, and an optimiser told only to remove
    # epitopes will happily return a soluble protein that does nothing, or an
    # active protein that precipitates. So every substitution offered here is
    # reported with what it does to the protein's own properties, from the same
    # module v2.6.0 uses, and nothing is applied automatically.
    #
    # What this is not: it is not an epitope-removal optimiser. Picking the
    # substitution needs a binding model to say the epitope is gone, and that
    # model is the user's installed predictor, not this application's.
    module Deimmunisation
      # Substitutions that usually preserve a protein's fold, by the chemistry
      # of the side chain. A conservative substitution is the place to start,
      # not a guarantee.
      CONSERVATIVE = {
        "A" => %w[G S V], "R" => %w[K Q], "N" => %w[Q S D], "D" => %w[E N],
        "C" => %w[S A], "Q" => %w[N E K], "E" => %w[D Q], "G" => %w[A S],
        "H" => %w[N Q Y], "I" => %w[L V M], "L" => %w[I V M], "K" => %w[R Q],
        "M" => %w[L I V], "F" => %w[Y L W], "P" => %w[A S G], "S" => %w[T A N],
        "T" => %w[S A V], "W" => %w[F Y], "Y" => %w[F H W], "V" => %w[I L A]
      }.freeze

      # Residues that do structural work out of proportion to their number, and
      # which a substitution should not touch without a reason.
      STRUCTURAL = %w[C P G].freeze

      # Said on every answer.
      NOT_AN_OPTIMISER =
        "This is not an epitope-removal optimiser. It offers conservative substitutions inside " \
        "the peptide you named, with what each does to the protein's own properties, and it " \
        "applies none of them. Whether a substitution actually removes the epitope is a " \
        "question for your installed binding predictor, and whether the protein still works is " \
        "a question for your assay. Both have to be answered before a variant is used."

      # Said wherever function comes up.
      THE_TWO_PULL_APART =
        "Epitope removal and protein function pull in opposite directions more often than not: " \
        "the residues that anchor a peptide in the groove are frequently the residues that hold " \
        "the fold together. A variant that lost its epitopes and its activity is the common " \
        "outcome of optimising for one of them alone, and a variant judged only on activity in " \
        "a dish has not been judged on the other at all."

      # One substitution that could be made.
      Substitution = Struct.new(:position, :from, :to, :conservative, :structural, :caution,
                                keyword_init: true) do
        # How the substitution is written in a report.
        def label = "p.#{from}#{position}#{to}"

        # Hash form for reports and the windows.
        def to_h
          { position: position, from: from, to: to, label: label,
            conservative: conservative, structural: structural, caution: caution }.compact
        end
      end

      module_function

      # :call-seq:
      #   Deimmunisation.options(sequence, epitope:, conservative_only: true) -> Hash
      #
      # The substitutions that could be made inside one epitope of a protein,
      # with what each does to the protein's properties.
      def options(sequence, epitope:, conservative_only: true)
        residues = sequence.to_s.upcase.gsub(/[^A-Z]/, "")
        offset = residues.index(epitope.to_s.upcase)
        if offset.nil?
          raise ValidationError,
                "#{epitope} does not occur in the sequence given"
        end

        found = substitutions(residues, offset, epitope.to_s.upcase, conservative_only)
        { epitope: epitope.to_s.upcase, at: offset + 1,
          substitutions: found.map { |entry| with_properties(residues, entry) },
          notes: notes_for(found, conservative_only) }
      end

      # Every substitution inside the epitope.
      def substitutions(residues, offset, epitope, conservative_only)
        epitope.chars.each_with_index.flat_map do |from, index|
          position = offset + index + 1
          replacements = conservative_only ? CONSERVATIVE.fetch(from, []) : alternatives(from)
          replacements.map do |to|
            Substitution.new(position: position, from: from, to: to,
                             conservative: CONSERVATIVE.fetch(from, []).include?(to),
                             structural: STRUCTURAL.include?(from),
                             caution: caution_for(from, residues, position))
          end
        end
      end

      # Every amino acid other than the one there.
      def alternatives(from) = CONSERVATIVE.keys.reject { |residue| residue == from }

      # What to be careful of at this residue.
      def caution_for(from, residues, position)
        if from == "C"
          return "a cysteine may be in a disulphide bond: substituting it can unfold the protein " \
                 "or, worse, leave it folded and inactive"
        end
        if from == "P"
          return "a proline sets the backbone's geometry; substituting one is a change to the " \
                 "fold, not to a side chain"
        end
        if from == "G"
          return "a glycine is often where the backbone needs to turn, and no other residue has " \
                 "its freedom"
        end
        if in_patch?(residues, position)
          return "this residue sits in an unusually hydrophobic stretch, which is usually a " \
                 "buried core rather than a surface"
        end

        nil
      end

      # Whether a residue falls in one of the protein's hydrophobic windows.
      def in_patch?(residues, position)
        Effector::Properties.patches(residues).any? do |patch|
          position.between?(patch.start, patch.finish)
        end
      end

      # One substitution with what it does to the protein's properties.
      def with_properties(residues, entry)
        variant = residues.dup
        variant[entry.position - 1] = entry.to
        before = Effector::Properties.assess(residues)
        after = Effector::Properties.assess(variant)
        entry.to_h.merge(
          isoelectric_point: after.isoelectric_point.round(2),
          isoelectric_shift: (after.isoelectric_point - before.isoelectric_point).round(2),
          hydrophobic_windows: after.patches.length,
          windows_before: before.patches.length
        )
      end

      # What the designer has to be told.
      def notes_for(found, conservative_only)
        notes = [NOT_AN_OPTIMISER, THE_TWO_PULL_APART]
        structural = found.select(&:structural).map(&:from).uniq
        unless structural.empty?
          notes << "The epitope contains #{structural.join(", ")}, " \
                   "#{structural.length == 1 ? "which does" : "which do"} structural work: a " \
                   "substitution there is a change to the fold."
        end
        if conservative_only
          notes << "Only conservative substitutions are listed. A non-conservative one may be " \
                   "the only way to remove a strong anchor residue, and it is the one most " \
                   "likely to cost function."
        end
        notes << "Re-run the stability and solubility report on the variant, not only on the " \
                 "original: that is what the figures beside each substitution are for."
        notes
      end

      private_class_method :substitutions, :caution_for, :with_properties, :notes_for,
                           :in_patch?, :alternatives
    end
  end
end
