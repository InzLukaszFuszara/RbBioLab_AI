# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

module RbBioLab
  module Parameters
    # The inputs the immunogenicity modules take, added in v2.8.0.
    #
    # Reused rather than declared again: +--residues+ from the engineering
    # group for a protein sequence the user supplies, +--allele+ from the
    # consequence group for the edited coding sequence, +--protein+ for an
    # identifier, and +--top+ for how many rows to show.
    #
    # +--hla+ is the patient's own HLA type. It is as personal as a genome, so
    # it is handled under the same rule as every other genetic datum in this
    # application: it stays in the local project store, nothing uploads it, and
    # no window offers to send it anywhere.
    module Immunity
      # The protein, the class, and what has already been characterised.
      EPITOPES = [
        { key: :antigen, flag: "--antigen", arg: "NAME", kind: :text,
          help: "the protein the question is about, e.g. SpCas9 or AAV9" },
        # A declared default, because class I is what most of this literature is
        # about and an undeclared dropdown would answer for the user anyway.
        { key: :mhc_class, flag: "--mhc-class", arg: "CLASS", kind: :choice, default: "i",
          choices: %w[i ii], help: "MHC class, default i" },
        { key: :iedb, flag: "--iedb", arg: "PATH", kind: :file,
          help: "an IEDB export you downloaded, for characterised epitopes" },
        { key: :hla, flag: "--hla", arg: "TYPE", kind: :text,
          help: "the donor's HLA allele, e.g. HLA-A*02:01; stays in the local project store" },
        { key: :predictor, flag: "--predictor", arg: "NAME", kind: :text,
          help: "an installed binding predictor to use; none ships with this application" },
        { key: :peptide_length, flag: "--peptide-length", arg: "N", kind: :integer,
          help: "peptide length to enumerate, default 9 for class I and 15 for class II" }
      ].freeze

      # What the edit created, and what it could be compared against.
      NOVELTY = [
        { key: :proteome, flag: "--proteome", arg: "PATH", kind: :file,
          help: "a reference proteome FASTA you downloaded" },
        { key: :junction, flag: "--junction", arg: "N", kind: :integer,
          help: "residue where the new sequence begins, so spanning peptides are marked" },
        { key: :epitope, flag: "--epitope", arg: "PEPTIDE", kind: :text,
          help: "the peptide to work on, as residues" },
        { key: :presented, flag: "--presented", arg: "LIST", kind: :list,
          help: "peptides found in a ligandome run, comma-separated" }
      ].freeze
    end
  end
end
