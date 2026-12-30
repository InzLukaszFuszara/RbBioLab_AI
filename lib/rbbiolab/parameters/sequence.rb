# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

module RbBioLab
  module Parameters
    # The sequence, reference, design and target parameters.
    module Sequence
      # Where the sequence being worked on comes from.
      SEQUENCE = [
        { key: :fasta, flag: "--fasta", arg: "PATH", kind: :file,
          help: "FASTA file with the target sequence" },
        { key: :genbank, flag: "--genbank", arg: "PATH", kind: :file,
          help: "GenBank file with the target sequence" },
        { key: :reference, flag: "--reference", arg: "PATH", kind: :file,
          help: "FASTA to scan for off-targets" }
      ].freeze

      # Nuclease, spacer and the off-target budgets.
      DESIGN = [
        { key: :nuclease, flag: "--nuclease", arg: "NAME", kind: :choice, default: "SpCas9", preset: true,
          choices: :nucleases, help: "nuclease, default SpCas9" },
        { key: :spacer, flag: "--spacer", arg: "BASES", kind: :bases,
          help: "protospacer for an off-target scan" },
        { key: :max_mismatches, flag: "--max-mismatches", arg: "N", kind: :integer, default: 3, preset: true,
          help: "off-target mismatch budget" },
        { key: :top, flag: "--top", arg: "N", kind: :integer,
          help: "report only the N best candidates" },
        { key: :max_bulge, flag: "--max-bulge", arg: "N", kind: :integer,
          help: "looped-out bases allowed in an off-target" },
        { key: :genome, flag: "--genome", arg: "PATH", kind: :file,
          help: "FASTA genome to scan record by record" }
      ].freeze

      # What is being treated, in which cells, and on what evidence.
      TARGET = [
        { key: :gene, flag: "--gene", arg: "SYMBOL", kind: :text, help: "target gene symbol" },
        { key: :context, flag: "--context", arg: "NAME", kind: :text,
          help: "target cell type or context" },
        { key: :delivery, flag: "--delivery", arg: "NAME", kind: :text, help: "delivery format" },
        { key: :intent, flag: "--intent", arg: "TEXT", kind: :text,
          help: "what the design is for" },
        { key: :consequence, flag: "--consequence", arg: "NAME", kind: :text,
          help: "variant consequence, e.g. missense" },
        { key: :inheritance, flag: "--inheritance", arg: "NAME", kind: :text,
          help: "inheritance pattern, e.g. recessive" },
        # The zygosity changes the strategy, so no value of it is a safe
        # default: the field answers "not stated" until the user says, and the
        # strategy is built without it.
        { key: :zygosity, flag: "--zygosity", arg: "NAME", kind: :choice,
          choices: [Parameters::NOT_STATED, "heterozygous", "homozygous",
                    "compound_heterozygous"].freeze,
          default: Parameters::NOT_STATED,
          help: "heterozygous, homozygous or compound_heterozygous" },
        { key: :cell_type, flag: "--cell-type", arg: "NAME", kind: :text,
          help: "target cell type for the strategy" },
        { key: :evidence, flag: "--evidence", arg: "LIST", kind: :list,
          help: "functional evidence, comma separated" },
        { key: :last_exon, flag: "--last-exon", kind: :flag,
          help: "the variant escapes nonsense-mediated decay" },
        { key: :cell_autonomous, flag: "--not-cell-autonomous", kind: :flag, value: false,
          help: "the gene product acts outside the edited cell" }
      ].freeze

      # Patient data, assemblies and the cache.
      DATA = [
        { key: :variants, flag: "--variants", arg: "PATH", kind: :file,
          help: "patient VCF to overlay on the candidates" },
        { key: :chromosome, flag: "--chromosome", arg: "NAME", kind: :text,
          help: "chromosome the target sits on" },
        { key: :sample, flag: "--sample", arg: "NAME", kind: :text,
          help: "sample in a multi-sample VCF" },
        { key: :assembly, flag: "--assembly", arg: "NAME", kind: :text, default: "GRCh38",
          help: "reference assembly, default GRCh38" },
        { key: :offline, flag: "--offline", kind: :flag, help: "never go to the network" }
      ].freeze

      # Every parameter declared here, in the order the help text lists them.
      ALL = (SEQUENCE + DESIGN + TARGET + DATA).freeze
    end
  end
end
