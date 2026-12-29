# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

module RbBioLab
  module Parameters
    # The inputs the product-characterisation modules take, added in v2.11.0.
    #
    # Reused rather than declared again: +--residues+ for the protein a
    # stability scan reads, +--enzymes+ for the process enzymes a residual
    # assay looks for, +--route+ for how the product is given, +--duration+ for
    # the interval an effect was measured over, and +--mark+ for the mark whose
    # durability is in question.
    #
    # Nothing here declares a limit, a specification or an acceptance
    # criterion, and there is deliberately no flag for one: a limit is the
    # sponsor's to propose and the regulator's to accept, so this application
    # has nowhere to put one.
    module Product
      # What was made, and what was measured on it.
      BATCH = [
        # A declared default, because a dropdown with nothing chosen would
        # answer for the user and the RNP is the product most of this
        # application's own work is about.
        { key: :product, flag: "--product", arg: "KIND", kind: :choice, default: "rnp",
          choices: %w[rnp aav cell], help: "the kind of product, default rnp" },
        { key: :attributes, flag: "--attributes", arg: "PAIRS", kind: :pairs,
          help: "attribute=value pairs you measured, e.g. empty_capsids=0.22" },
        { key: :impurities, flag: "--impurities", arg: "PAIRS", kind: :pairs,
          help: "impurity=value pairs you measured, e.g. endotoxin=0.05" },
        { key: :liabilities, flag: "--liabilities", arg: "LIST", kind: :list,
          help: "sequence liabilities to look for, comma-separated; all of them by default" },
        { key: :conditions, flag: "--conditions", arg: "LIST", kind: :list,
          help: "storage conditions of a stability study, comma-separated" }
      ].freeze

      # What the patient's blood is asked.
      MONITORING = [
        { key: :panels, flag: "--panels", arg: "LIST", kind: :list,
          help: "biomarker panels, comma-separated: complement, inflammation, discovery, " \
                "immunity or research" },
        { key: :biomarker, flag: "--biomarker", arg: "NAME", kind: :text,
          help: "one biomarker, e.g. sc5b9" },
        { key: :dividing, flag: "--dividing", arg: nil, kind: :flag,
          help: "the target cells divide, which changes the durability question entirely" },
        { key: :per_cell, flag: "--per-cell", arg: nil, kind: :flag,
          help: "the effect was measured per cell rather than as a population mean" },
        { key: :mark, flag: "--mark", arg: "NAME", kind: :text,
          help: "the epigenetic mark whose durability is in question, e.g. 5mC or H3K27me3" },
        { key: :interval, flag: "--interval", arg: "DAYS", kind: :integer,
          help: "days the effect was measured over; that interval is the durability claim" }
      ].freeze
    end
  end
end
