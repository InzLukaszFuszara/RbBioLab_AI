# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

module RbBioLab
  module Parameters
    # The inputs the multi-omic validation modules take, added in v2.9.0.
    #
    # Reused rather than declared again: +--residues+ for a protein sequence
    # the user supplies, +--proteome+ for the reference the peptide uniqueness
    # check needs, +--readout+ for what was measured, +--cell-type+ for the
    # cells the plan is for, and +--top+ for how many rows to show.
    #
    # +--assay+ already means the off-target assay a table came from, so the
    # list a validation plan is built from is +--assays+ and the two keep their
    # own meanings.
    module Multiomic
      # The plan: what it has to settle, and which assays are in it.
      PLAN = [
        { key: :aim, flag: "--aim", arg: "TEXT", kind: :text,
          help: "the question the plan has to settle, in your own words" },
        { key: :assays, flag: "--assays", arg: "LIST", kind: :list,
          help: "assays in the plan, comma-separated, e.g. atac,dcas9_chip" },
        { key: :family, flag: "--family", arg: "NAME", kind: :text,
          help: "list one family of assays: epigenetic, methylation, architecture or " \
                "single_cell" }
      ].freeze

      # The long-read run, which is the only way to put sequence and
      # methylation on the same molecule.
      PHASING = [
        { key: :locus, flag: "--locus", arg: "NAME", kind: :text,
          help: "the locus the run is for" },
        # A declared default: a dropdown with nothing chosen would answer for
        # the user, and nanopore is the platform that separates 5mC from 5hmC.
        { key: :platform, flag: "--platform", arg: "NAME", kind: :choice, default: "nanopore",
          choices: %w[nanopore pacbio], help: "long-read platform, default nanopore" },
        { key: :span, flag: "--span", arg: "N", kind: :integer,
          help: "bases the reads have to span, default 20000" },
        { key: :subclone, flag: "--subclone", arg: "SHARE", kind: :float,
          help: "share of cells carrying the edit, as a fraction, e.g. 0.05" }
      ].freeze

      # The targeted mass-spectrometry assay, and the mosaic question.
      PEPTIDES = [
        # A declared default, for the same reason: trypsin is what a laboratory
        # digests with unless it has a reason not to.
        { key: :protease, flag: "--protease", arg: "NAME", kind: :choice, default: "trypsin",
          choices: %w[trypsin lys_c glu_c chymotrypsin],
          help: "protease to digest with, default trypsin" },
        { key: :region, flag: "--region", arg: "FIRST-LAST", kind: :text,
          help: "residues the edit changed, e.g. 140-160" },
        { key: :missed, flag: "--missed-cleavages", arg: "N", kind: :integer,
          help: "missed cleavages to allow, default 1" },
        { key: :mean, flag: "--mean", arg: "VALUE", kind: :float,
          help: "the bulk value measured, which the distributions are read against" },
        { key: :maximum, flag: "--maximum", arg: "VALUE", kind: :float,
          help: "the largest value the readout can take, default 1" }
      ].freeze
    end
  end
end
