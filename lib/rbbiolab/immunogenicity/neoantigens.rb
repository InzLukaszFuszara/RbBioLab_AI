# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require_relative "../errors"
require_relative "../evidence"
require_relative "../immunogenicity"
require_relative "epitopes"

module RbBioLab
  module Immunogenicity
    # The peptides the edit itself created, which are in no reference proteome.
    #
    # A frameshift allele translates into a stretch of sequence that exists
    # nowhere in the patient — which is exactly the definition of a neoantigen,
    # and the reason this question belongs to editing rather than to oncology
    # alone. Central tolerance cannot have removed T cells against a sequence
    # the body has never made, so a novel peptide from a frameshift has a better
    # chance of being recognised than one from the editor protein, which at
    # least resembles something.
    #
    # What this module does is set difference, not prediction: it lists the
    # peptides of the edited product that do not occur in the reference proteome
    # the user supplied. Whether any of them is presented and recognised is the
    # experiment of the immunopeptidomics module.
    module Neoantigens
      # Said on every answer.
      NOVEL_IS_NOT_PRESENTED =
        "A novel peptide is a peptide that is not in the reference proteome given, and nothing " \
        "more. Presentation needs the proteasome to make it, a transporter to carry it and one " \
        "of the patient's own HLA alleles to bind it; recognition needs a T cell that survived " \
        "selection. This list is the input to those questions, not an answer to them."

      # Said wherever tolerance comes up.
      TOLERANCE_ARGUMENT =
        "A sequence the body has never made cannot have been used to delete the T cells that " \
        "would recognise it. That is the reason a frameshift neoantigen deserves attention " \
        "even where an editor protein's peptides do not — and the reason a therapeutic " \
        "frameshift is not the same kind of event as a silent correction."

      # One peptide the edit created.
      Novel = Struct.new(:sequence, :start, :stop, :spans_junction, :from, keyword_init: true) do
        # How the peptide is written in a report.
        def label = "#{sequence} (#{start}-#{stop}#{", spans the junction" if spans_junction})"

        # Hash form for reports and the windows.
        def to_h
          { sequence: sequence, start: start, stop: stop, spans_junction: spans_junction,
            from: from }
        end
      end

      module_function

      # :call-seq:
      #   Neoantigens.novel(edited, reference:, length: 9, junction: nil) -> array of Novel
      #
      # The peptides of the edited protein that occur nowhere in the reference
      # proteome. +reference+ is the proteome the user supplied, as one string
      # or an Array of sequences; +junction+ is the residue where the new
      # sequence begins, so that the peptides spanning it are marked.
      def novel(edited, reference:, length: 9, junction: nil)
        proteome = Array(reference).map { |entry| entry.to_s.upcase }.join("\u0000")
        raise ValidationError, "a novel-peptide list needs a reference proteome" if
          proteome.gsub("\u0000", "").empty?

        Epitopes.peptides(edited, length: length).filter_map do |peptide|
          next if proteome.include?(peptide.sequence)

          Novel.new(sequence: peptide.sequence, start: peptide.start, stop: peptide.stop,
                    spans_junction: junction && peptide.start <= junction && peptide.stop >= junction,
                    from: :edited_product)
        end
      end

      # :call-seq:
      #   Neoantigens.read_proteome(path) -> array of String
      #
      # The sequences of a proteome FASTA the user downloaded. Nothing here
      # fetches one: a proteome is the user's own file, as the proteome
      # catalogue of v2.5.0 already requires.
      def read_proteome(path)
        File.read(path).split(/^>.*$/).map { |entry| entry.gsub(/\s+/, "").upcase }
            .reject(&:empty?)
      end

      # :call-seq:
      #   Neoantigens.assess(edited, reference:, junction: nil, length: 9) -> Hash
      #
      # The novel peptides with what can be said about them.
      def assess(edited, reference:, junction: nil, length: 9)
        found = novel(edited, reference: reference, length: length, junction: junction)
        spanning = found.select(&:spans_junction)
        { length: length, novel: found.map(&:to_h), spanning: spanning.length,
          claims: [Evidence.claim("#{found.length} peptide(s) of #{length} residues do not " \
                                  "occur in the reference proteome given", :measured_here,
                                  source: "set difference against the proteome supplied")],
          notes: notes_for(found, spanning, junction) }
      end

      # What the designer has to be told.
      def notes_for(found, spanning, junction)
        notes = [NOVEL_IS_NOT_PRESENTED]
        notes << TOLERANCE_ARGUMENT unless found.empty?
        if junction && spanning.any?
          notes << "#{spanning.length} peptide(s) span the junction at residue #{junction}: " \
                   "those are the ones the edit is wholly responsible for, since every residue " \
                   "on one side of the junction is new."
        end
        if found.empty?
          notes << "No peptide of this length is absent from the proteome given. Check that " \
                   "the proteome is the right one and complete: a partial proteome makes " \
                   "everything look novel, and a proteome including the edited product makes " \
                   "nothing look novel."
        end
        notes << "A silent or conservative correction creates no novel peptide at all, which " \
                 "is one of the arguments for a precise edit over a frameshift where both " \
                 "would do."
        notes
      end

      private_class_method :notes_for
    end
  end
end
