# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

module RbBioLab
  module Parameters
    # The inputs the crop commands take, added in v3.4.0.
    #
    # Reused rather than declared again: +--spacer+ for the spacer a homoeolog
    # comparison is run with, +--nuclease+ for the PAM it must satisfy,
    # +--max-mismatches+ for how far a copy may differ before it is left out,
    # +--top+ for how many pairs a deletion search keeps, and +--start-site+ for
    # the transcription start site a promoter's offsets are measured from, which
    # module 16a already declared and means exactly the same thing here.
    module Crop
      # Which crop genome a question is asked about.
      GENOME = [
        { key: :crop, flag: "--crop", arg: "NAME", kind: :choice,
          choices: %w[rice wheat tomato cassava banana],
          help: "the crop reference genome: rice, wheat, tomato, cassava or banana" }
      ].freeze

      # The copies of a gene a spacer is compared against.
      COPIES = [
        { key: :gene_copies, flag: "--gene-copies", arg: "PAIRS", kind: :pairs,
          help: "label=path entries, one per copy of the gene, e.g. " \
                "5A=wheat_TaMLO_A1.fa,4B=wheat_TaMLO_B1.fa,4D=wheat_TaMLO_D1.fa" }
      ].freeze

      # The pair of cuts a deletion is planned between.
      EXCISION = [
        { key: :left_spacer, flag: "--left-spacer", arg: "SPACER", kind: :text,
          help: "the spacer of the guide that cuts further 5'" },
        { key: :right_spacer, flag: "--right-spacer", arg: "SPACER", kind: :text,
          help: "the spacer of the guide that cuts further 3'" },
        { key: :deletion, flag: "--deletion", arg: "RANGE", kind: :text,
          help: "the deletion sizes to look for, as FROM-TO in bases, e.g. 40-60" }
      ].freeze

      # The named elements of a promoter, and where the gene starts.
      ELEMENTS = [
        { key: :elements, flag: "--elements", arg: "PAIRS", kind: :pairs,
          help: "name=sequence entries for the published elements to look for, e.g. " \
                "\"TalC EBE=CATGCATGTCAGCAGCTGGTCAT\"" }
      ].freeze
    end
  end
end
