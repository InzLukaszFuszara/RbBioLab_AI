# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

module RbBioLab
  module Parameters
    # The editor, donor, cloning, parts and delivery parameters.
    module Construct
      # Editors: what to write, where, and with which system.
      EDITOR = [
        { key: :position, flag: "--position", arg: "N", kind: :integer,
          help: "0-based position of the edit" },
        { key: :from, flag: "--from", arg: "BASE", kind: :bases,
          help: "base now at that position" },
        { key: :to, flag: "--to", arg: "BASES", kind: :bases, help: "base or bases to write" },
        { key: :delete, flag: "--delete", arg: "N", kind: :integer,
          help: "delete N bases at --position" },
        { key: :editor, flag: "--editor", arg: "NAME", kind: :text,
          help: "base editor to use, default every one that fits" },
        { key: :cut_site, flag: "--cut-site", arg: "N", kind: :integer,
          help: "cut site for a repair-outcome prediction" },
        { key: :tss, flag: "--tss", arg: "N", kind: :integer,
          help: "transcription start site, 0-based" },
        { key: :effector, flag: "--effector", arg: "NAME", kind: :text,
          help: "dCas9 effector, e.g. KRAB or VPR" },
        # A declared default, because this is a dropdown: a GTK dropdown has
        # its first entry selected, so an optional choice with no default
        # answers for a user who leaves it alone. Forward is both the first
        # entry and what every caller already treats a missing value as.
        { key: :orientation, flag: "--orientation", arg: "NAME", kind: :choice,
          choices: %w[forward reverse], default: "forward",
          help: "strand the gene is transcribed from" },
        { key: :cargo, flag: "--cargo", arg: "N", kind: :integer,
          help: "cargo length in base pairs" },
        { key: :system, flag: "--system", arg: "NAME", kind: :text,
          help: "integrase system, default Bxb1" },
        { key: :model, flag: "--model", arg: "NAME", kind: :text, help: "on-target scoring model" }
      ].freeze

      # Donor design, digests, assembly and what is written out.
      DONOR = [
        { key: :format, flag: "--format", arg: "NAME", kind: :text, help: "donor or export format" },
        { key: :cds, flag: "--cds", arg: "FROM-TO", kind: :text,
          help: "coding sequence range, 0-based half-open" },
        { key: :splice_sites, flag: "--splice-sites", arg: "LIST", kind: :integer_list,
          help: "exon boundary positions" },
        { key: :insert, flag: "--insert", arg: "PATH", kind: :file, help: "FASTA with the insert" },
        { key: :insert_sequence, flag: "--insert-sequence", arg: "BASES", kind: :bases,
          help: "bases to insert" },
        { key: :enzymes, flag: "--enzymes", arg: "LIST", kind: :list, help: "restriction enzymes" },
        # Restriction cloning is what the window assembles with when the
        # field is left alone, so that is what the field shows.
        { key: :route, flag: "--route", arg: "NAME", kind: :choice,
          choices: %w[restriction golden_gate gibson], default: "restriction",
          help: "restriction, golden_gate or gibson" },
        { key: :purpose, flag: "--purpose", arg: "NAME", kind: :choice,
          choices: %w[pcr qpcr sanger ngs], default: "pcr",
          help: "pcr, qpcr, sanger or ngs" },
        { key: :keep, flag: "--keep", arg: "LIST", kind: :list,
          help: "codon indices to leave alone" },
        { key: :min_codons, flag: "--min-codons", arg: "N", kind: :integer,
          help: "shortest reading frame to report" },
        { key: :name, flag: "--name", arg: "TEXT", kind: :text, help: "name for the construct" },
        { key: :linear, flag: "--linear", kind: :flag,
          help: "the construct is linear, not circular" },
        { key: :output, flag: "--output", arg: "PATH", kind: :save, help: "file to write" }
      ].freeze

      # The parts catalogue and the cassette builder. The catalogue holds a
      # part's length, source and licence; no part sequence ships with it.
      PART = [
        { key: :marker, flag: "--marker", arg: "NAME", kind: :text,
          help: "selection marker, e.g. PuroR" },
        { key: :part, flag: "--part", arg: "NAME", kind: :text, help: "catalogued part to express" },
        { key: :promoter, flag: "--promoter", arg: "NAME", kind: :text, default: "EFS",
          help: "promoter part, default EFS" },
        { key: :terminator, flag: "--terminator", arg: "NAME", kind: :text, default: "SV40_polyA",
          help: "polyA part, default SV40_polyA" },
        { key: :linker, flag: "--linker", arg: "NAME", kind: :text,
          help: "linker part between a gene and a marker" },
        { key: :excisable, flag: "--excisable", kind: :flag, help: "flank the cassette with loxP" }
      ].freeze

      # Payloads, vectors, ex-vivo reactions and the animal a dose is for.
      DELIVERY = [
        { key: :payload, flag: "--payload", arg: "NAME", kind: :choice,
          choices: %w[rnp mrna plasmid], default: "rnp", help: "rnp, mrna or plasmid" },
        # An LNP carries RNA, and the three cargoes it can carry are not the
        # three a payload plan compares, so the field is its own.
        { key: :lnp_payload, flag: "--lnp-payload", arg: "NAME", kind: :choice,
          choices: %w[mrna_sgrna mrna sgrna], default: "mrna_sgrna",
          help: "what the particle carries: mrna, sgrna or both" },
        # A donor is a fact about the experiment, not a setting: where a window
        # only reports what it was given, the field says nothing until told.
        { key: :donor, flag: "--donor", arg: "NAME", kind: :choice,
          choices: [Parameters::NOT_STATED, "ssodn", "none"].freeze,
          default: Parameters::NOT_STATED, help: "donor carried on a gold particle" },
        { key: :tissue, flag: "--tissue", arg: "NAME", kind: :text,
          help: "tissue the vector must reach" },
        { key: :serotype, flag: "--serotype", arg: "NAME", kind: :text,
          help: "AAV serotype, e.g. AAV9" },
        { key: :vector, flag: "--vector", arg: "NAME", kind: :text,
          help: "integrating vector to assess" },
        { key: :copies, flag: "--copies", arg: "N", kind: :integer, help: "vector copies per cell" },
        { key: :cell_count, flag: "--cell-count", arg: "N", kind: :integer,
          help: "cells in one reaction" },
        { key: :species, flag: "--species", arg: "NAME", kind: :text,
          help: "animal species for a vector dose" },
        { key: :tissues, flag: "--tissues", arg: "LIST", kind: :pairs,
          help: "TISSUE=VALUE pairs you measured" },
        { key: :weight, flag: "--weight", arg: "KG", kind: :float, help: "one animal's weight" },
        { key: :level, flag: "--level", arg: "NAME", kind: :choice, choices: %w[low mid high],
          default: "mid", help: "low, mid or high in the published range" },
        # The route a vector was given by, which decides which published study
        # the biodistribution comes from. The assembly route is +--route+ and
        # means something else entirely.
        { key: :administration, flag: "--administration", arg: "NAME", kind: :choice,
          choices: %w[intravenous intramuscular subretinal intracerebral local],
          default: "intravenous", help: "how the vector was given to the animal" },
        { key: :jurisdiction, flag: "--jurisdiction", arg: "CODE", kind: :choice,
          choices: %w[pl eu], default: "pl", help: "pl or eu, for the regulatory path" }
      ].freeze

      # Every parameter declared here.
      ALL = (EDITOR + DONOR + PART + DELIVERY).freeze
    end
  end
end
