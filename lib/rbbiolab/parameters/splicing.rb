# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

module RbBioLab
  module Parameters
    # The inputs the splicing commands take, added in v3.6.0.
    #
    # Reused rather than declared again: +--minimum-score+ is already the
    # threshold a scan reports above, and a consensus match count is the same
    # kind of threshold.
    #
    # Declared here because the existing flag means something else:
    # +--allele+ is a file of alleles in the sense of a variant table, so the
    # second sequence a comparison needs is +--allele-sequence+; +--length+ is
    # already a simulation's length in nanoseconds, so the exons are
    # +--exon-lengths+.
    module Splicing
      # The second sequence of a comparison: the same locus, other allele.
      ALLELE_SEQUENCE = [
        { key: :allele_sequence, flag: "--allele-sequence", arg: "PATH", kind: :file,
          help: "FASTA of the same locus carrying the other allele, to compare against the " \
                "sequence that is open" }
      ].freeze

      # The exons of the transcript, and which of them are gone.
      EXONS = [
        { key: :exon_lengths, flag: "--exon-lengths", arg: "LENGTHS", kind: :integer_list,
          help: "the length in bases of each exon in the range being considered, in order, " \
                "from the annotation of the transcript, e.g. \"176,148,150,186,102,109,233\"" },
        { key: :first_exon, flag: "--first-exon", arg: "N", kind: :integer,
          help: "the number of the first exon given, so the answer names the exons as the " \
                "clinic does (default 1)" },
        { key: :missing_exons, flag: "--missing-exons", arg: "NUMBERS", kind: :integer_list,
          help: "the exons a deletion has already taken out, by number" },
        { key: :skip_exons, flag: "--skip-exons", arg: "NUMBERS", kind: :integer_list,
          help: "the exons the treatment would take out as well, by number" }
      ].freeze
    end
  end
end
