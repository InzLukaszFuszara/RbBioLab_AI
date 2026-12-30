# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

module RbBioLab
  module Parameters
    # The inputs the integration modules take, added in v2.12.0.
    #
    # Reused rather than declared again: +--cell-type+ for the cells every
    # chain is about, and +--readout+ for what the phenotype assay reports.
    #
    # The system a threshold is fitted in is +--model-system+, because
    # +--system+ already means the integrase system and +--species+ takes an
    # animal rather than a cell line or an organoid.
    #
    # Declared here: +--measurements+ carries one number per level of the
    # chain, which is the one input shape nothing else in the application has.
    module Integration
      # The chain, and the measurements on it.
      CHAIN = [
        { key: :measurements, flag: "--measurements", arg: "PAIRS", kind: :float_pairs,
          help: "level=value pairs relative to the control, e.g. " \
                "intervention=0.8,transcript=0.3,protein=0.95" },
        { key: :levels, flag: "--levels", arg: "LIST", kind: :list,
          help: "levels of the chain, comma-separated: intervention, chromatin, methylation, " \
                "transcript, protein, phenotype" },
        { key: :time_points, flag: "--time-points", arg: "LIST", kind: :integer_list,
          help: "days the levels are measured on, comma-separated" },
        { key: :series, flag: "--series", arg: "PAIRS", kind: :pairs,
          help: "level=v1|v2|v3 series in time order, each relative to the control" }
      ].freeze

      # The two alleles, read separately.
      ALLELES = [
        { key: :edited_allele, flag: "--edited-allele", arg: "VALUE", kind: :float,
          help: "the edited allele's reading" },
        { key: :other_allele, flag: "--other-allele", arg: "VALUE", kind: :float,
          help: "the other allele's reading" },
        # A declared default, because a dropdown with nothing chosen would
        # answer for the user and expression is the commoner question.
        { key: :allelic_kind, flag: "--allelic", arg: "KIND", kind: :choice,
          default: "expression", choices: %w[expression methylation],
          help: "what was read per allele, default expression" },
        { key: :phased, flag: "--phased", arg: nil, kind: :flag,
          help: "the reads were phased; without this there is no allele to attribute to" }
      ].freeze

      # The dose-response a threshold is fitted from.
      RESPONSE = [
        { key: :response, flag: "--response", arg: "PAIRS", kind: :float_pairs,
          help: "protein=readout pairs, both relative to the control" },
        { key: :model_system, flag: "--model-system", arg: "NAME", kind: :text,
          help: "the system it was measured in: cell_line, primary_cells, organoid, mouse, " \
                "rat, macaque or pig. A person is refused." }
      ].freeze
    end
  end
end
