# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

module RbBioLab
  module Parameters
    # The inputs the farm-animal commands take, added in v3.5.0.
    #
    # Reused rather than declared again: +--species+, which module 6 already
    # declares for the animal a published dose was measured in and which means
    # exactly the same thing here, +--spacer+ for the guide a haplotype is
    # compared against, and +--nuclease+ for the PAM that guide needs.
    #
    # Declared here because the existing flag means something else:
    # +--route+ is the assembly route, so the way an edit reaches an animal is
    # +--founder-route+; +--allele+ is a file of alleles, so the disease allele
    # a survey is asked for is +--disease-allele+.
    module Livestock
      # The variants that segregate around a guide in the breed being edited.
      SEGREGATING = [
        { key: :segregating, flag: "--segregating", arg: "PAIRS", kind: :pairs,
          help: "label=position entries for the variants genotyped in this breed, positions " \
                "0-based in the open sequence, e.g. \"codon 136=404,codon 154=458\"" }
      ].freeze

      # How an edit is to reach an animal.
      ROUTE = [
        { key: :founder_route, flag: "--founder-route", arg: "NAME", kind: :choice,
          choices: %w[zygote_injection primordial_germ_cells somatic_cell_transfer],
          default: "zygote_injection",
          help: "zygote_injection, primordial_germ_cells or somatic_cell_transfer" }
      ].freeze

      # Which published disease allele a survey is asked for, and the genotype
      # counts the user measured themselves.
      SURVEY = [
        { key: :disease_allele, flag: "--disease-allele", arg: "NAME", kind: :choice,
          choices: %w[blad cvm prnp_arr prnp_k222],
          help: "the allele to report surveys for: blad, cvm, prnp_arr or prnp_k222" },
        { key: :genotypes, flag: "--genotypes", arg: "COUNTS", kind: :integer_list,
          help: "your own genotype counts as REFERENCE,CARRIERS,HOMOZYGOUS, e.g. 184,16,0" }
      ].freeze
    end
  end
end
