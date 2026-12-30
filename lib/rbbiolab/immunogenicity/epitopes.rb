# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require_relative "../errors"
require_relative "../evidence"
require_relative "../immunogenicity"

module RbBioLab
  module Immunogenicity
    # The peptides a construct could present, and which of them somebody has
    # already seen presented.
    #
    # This module does **not** predict binding. It enumerates the peptides of a
    # protein at class I and class II lengths, matches them against epitopes the
    # user has downloaded from IEDB, and hands the rest to whichever predictor
    # the user has installed. That division is deliberate and is a licence
    # matter as much as a scientific one: MHCflurry is Apache-2.0 and can be
    # installed as a dependency, NetMHCpan is under a DTU academic licence and
    # cannot be redistributed, so neither is reimplemented here and no binding
    # score of this project's own is invented to fill the gap.
    #
    #   RbBioLab::Immunogenicity::Epitopes.peptides(sequence, length: 9)
    module Epitopes
      # The peptide lengths each class presents, and what each is.
      LENGTHS = {
        i: { lengths: (8..11).to_a, usual: 9,
             note: "class I presents peptides of 8 to 11 residues, most often 9, to CD8 T " \
                   "cells; the peptides come from proteins degraded inside the cell, which " \
                   "includes a delivered editor" },
        ii: { lengths: (13..25).to_a, usual: 15,
              note: "class II presents longer peptides, 13 to 25 residues, to CD4 T cells, " \
                    "with a 9-residue core in the groove and the rest hanging out of it; this " \
                    "is the class that matters for an antibody response to the protein" }
      }.freeze

      # Said wherever a peptide list is reported.
      A_PEPTIDE_IS_NOT_AN_EPITOPE =
        "A peptide is not an epitope. Every protein of any length yields thousands of peptides " \
        "of these lengths; what makes one an epitope is being produced by the proteasome, " \
        "transported, bound by one of the patient's own HLA alleles and recognised by a T cell " \
        "that exists in that patient. This list is the first of those steps and none of the " \
        "others."

      # Said wherever a prediction would be expected and is not given.
      NO_BINDING_SCORE =
        "This application calculates no peptide-MHC binding score of its own. Binding " \
        "prediction is a trained model, and the good ones are MHCflurry, which is Apache-2.0 " \
        "and can be installed as a dependency, and NetMHCpan, which is under a DTU academic " \
        "licence and cannot be redistributed. Install one and register it; what is reported " \
        "here without one is the peptide list and the experimentally characterised epitopes " \
        "you have downloaded, which is a smaller claim honestly made."

      # One peptide of a protein.
      # +residues+ rather than +length+: a Struct member named +length+
      # overrides Struct#length, which the linter rightly objects to.
      Peptide = Struct.new(:sequence, :start, :stop, :residues, :mhc_class, :source,
                           keyword_init: true) do
        # How many residues the peptide has.
        def length = residues

        # How the peptide is written in a report.
        def label = "#{sequence} (#{start}-#{stop})"

        # Hash form for reports and the windows.
        def to_h
          { sequence: sequence, start: start, stop: stop, length: residues,
            mhc_class: mhc_class, source: source }.compact
        end
      end

      # One peptide somebody has characterised.
      Known = Struct.new(:sequence, :start, :stop, :allele, :assay, :outcome, :reference,
                         keyword_init: true) do
        # What can be said, with its level. An epitope characterised in an assay
        # is a published observation; one seen in several is replicated, which
        # the file the user downloaded does not tell us, so the level stays at
        # published once.
        def claim
          Evidence.claim("#{sequence} was characterised as #{outcome} with #{allele}",
                         :published_once, source: reference.to_s)
        end

        # Hash form for reports and the windows.
        def to_h
          { sequence: sequence, start: start, stop: stop, allele: allele, assay: assay,
            outcome: outcome, reference: reference }.compact
        end
      end

      class << self
        # The classes this module reasons about.
        def classes = LENGTHS.keys

        # What a class presents, and what that means.
        def presentation(mhc_class)
          LENGTHS.fetch(mhc_class.to_s.to_sym) do
            raise UnknownComponentError,
                  "unknown MHC class #{mhc_class.inspect}; known: #{classes.join(", ")}"
          end
        end

        # :call-seq:
        #   Epitopes.peptides(sequence, length: 9, mhc_class: :i) -> array of Peptide
        #
        # Every peptide of one length in a protein, in order.
        def peptides(sequence, length: 9, mhc_class: :i)
          residues = sequence.to_s.upcase.gsub(/[^A-Z]/, "")
          raise ValidationError, "a peptide list needs a protein sequence" if residues.empty?
          raise ValidationError, "length must be a positive number of residues" unless
            length.to_i.positive?
          return [] if residues.length < length

          (0..(residues.length - length)).map do |offset|
            Peptide.new(sequence: residues[offset, length], start: offset + 1,
                        stop: offset + length, residues: length,
                        mhc_class: mhc_class.to_s.to_sym)
          end
        end

        # :call-seq:
        #   Epitopes.read_iedb(path) -> array of Known
        #
        # The epitopes of an IEDB export the user downloaded. IEDB's database
        # licence is CC BY 4.0, so the user may hold and use the file; this
        # application still does not ship one, and nothing here fetches it.
        def read_iedb(path)
          rows = File.readlines(path).reject { |line| line.strip.empty? }
          header = rows.first.to_s.downcase
          body = header.include?("epitope") || header.include?("sequence") ? rows.drop(1) : rows
          body.filter_map { |line| known_from(line) }
        end

        # :call-seq:
        #   Epitopes.known_in(sequence, epitopes) -> array of Known
        #
        # The characterised epitopes that occur in a protein, with where each
        # one falls in it.
        def known_in(sequence, epitopes)
          residues = sequence.to_s.upcase.gsub(/[^A-Z]/, "")
          Array(epitopes).filter_map do |known|
            offset = residues.index(known.sequence.to_s.upcase)
            next if offset.nil?

            Known.new(sequence: known.sequence, start: offset + 1,
                      stop: offset + known.sequence.length, allele: known.allele,
                      assay: known.assay, outcome: known.outcome, reference: known.reference)
          end
        end

        # :call-seq:
        #   Epitopes.map(sequence, epitopes: [], mhc_class: :i, predictor: nil) -> Hash
        #
        # The peptide map of a protein: how many peptides there are, which of
        # them are characterised epitopes, and what an installed predictor made
        # of them. Without a predictor the answer says so rather than filling
        # the gap.
        def map(sequence, epitopes: [], mhc_class: :i, predictor: nil)
          presented = presentation(mhc_class)
          listed = peptides(sequence, length: presented[:usual], mhc_class: mhc_class)
          found = known_in(sequence, epitopes)
          { mhc_class: mhc_class.to_s.to_sym, peptides: listed.length,
            length: presented[:usual], known: found.map(&:to_h),
            claims: found.map { |known| known.claim.to_h },
            predicted: predictor && Predictors.run(predictor, listed.map(&:sequence)),
            notes: notes_for(presented, found, predictor) }
        end

        private

        # One row of an IEDB export.
        def known_from(line)
          fields = line.strip.split(/\t|,(?=(?:[^"]*"[^"]*")*[^"]*$)/).map do |field|
            field.to_s.strip.delete('"')
          end
          sequence = fields.find { |field| field.match?(/\A[ACDEFGHIKLMNPQRSTVWY]{7,}\z/) }
          return nil if sequence.nil?

          Known.new(sequence: sequence, allele: fields.find { |f| f.match?(/HLA-|H2-/) },
                    assay: fields.find { |f| f.match?(/assay|elispot|tetramer|ELISA/i) },
                    outcome: fields.find { |f| f.match?(/\A(Positive|Negative)/i) } || "reported",
                    reference: fields.find { |f| f.match?(/\A\d{7,8}\z/) })
        end

        # What the designer has to be told.
        def notes_for(presented, found, predictor)
          notes = [A_PEPTIDE_IS_NOT_AN_EPITOPE, presented[:note]]
          notes << NO_BINDING_SCORE if predictor.nil?
          unless found.empty?
            notes << "#{found.length} peptide(s) in this protein are epitopes somebody has " \
                     "already characterised. Those are observations, not predictions, and they " \
                     "are the strongest evidence in this answer."
          end
          if found.empty? && !Array(found).nil?
            notes << "No characterised epitope from the file given occurs in this protein. " \
                     "That is a statement about the file, not about the protein: IEDB holds " \
                     "what has been tested, and most peptides have not been."
          end
          notes
        end
      end
    end
  end
end
