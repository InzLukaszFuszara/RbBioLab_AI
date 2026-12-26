# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require_relative "errors"

module RbBioLab
  # The standard genetic code, with the lookups donor design and codon
  # optimisation need: translation, the synonyms of a codon, and how often each
  # synonym is used in human coding sequences.
  #
  #   RbBioLab::CodonTable.translate("ATGGCTTAA")      # => "MA*"
  #   RbBioLab::CodonTable.synonyms("CTG")             # => ["CTA", "CTC", ...]
  #   RbBioLab::CodonTable.usage("CTG")                # => 0.4
  #
  # Only the standard code (NCBI translation table 1) ships here; the
  # mitochondrial codes are not relevant to nuclear genome editing and are left
  # out rather than half-supported.
  #
  # The human usage figures are relative synonymous codon usage, each amino
  # acid's codons summing to 1.0. They come from the Kazusa codon usage
  # database's <em>Homo sapiens</em> table (Nakamura et al. 2000), rounded to
  # two decimals; they steer optimisation only, so the rounding is immaterial.
  module CodonTable
    # Codon to single-letter amino acid, +*+ for a stop codon.
    CODONS = {
      "TTT" => "F", "TTC" => "F", "TTA" => "L", "TTG" => "L",
      "CTT" => "L", "CTC" => "L", "CTA" => "L", "CTG" => "L",
      "ATT" => "I", "ATC" => "I", "ATA" => "I", "ATG" => "M",
      "GTT" => "V", "GTC" => "V", "GTA" => "V", "GTG" => "V",
      "TCT" => "S", "TCC" => "S", "TCA" => "S", "TCG" => "S",
      "CCT" => "P", "CCC" => "P", "CCA" => "P", "CCG" => "P",
      "ACT" => "T", "ACC" => "T", "ACA" => "T", "ACG" => "T",
      "GCT" => "A", "GCC" => "A", "GCA" => "A", "GCG" => "A",
      "TAT" => "Y", "TAC" => "Y", "TAA" => "*", "TAG" => "*",
      "CAT" => "H", "CAC" => "H", "CAA" => "Q", "CAG" => "Q",
      "AAT" => "N", "AAC" => "N", "AAA" => "K", "AAG" => "K",
      "GAT" => "D", "GAC" => "D", "GAA" => "E", "GAG" => "E",
      "TGT" => "C", "TGC" => "C", "TGA" => "*", "TGG" => "W",
      "CGT" => "R", "CGC" => "R", "CGA" => "R", "CGG" => "R",
      "AGT" => "S", "AGC" => "S", "AGA" => "R", "AGG" => "R",
      "GGT" => "G", "GGC" => "G", "GGA" => "G", "GGG" => "G"
    }.freeze

    # Relative synonymous codon usage in human coding sequences.
    HUMAN_USAGE = {
      "TTT" => 0.45, "TTC" => 0.55, "TTA" => 0.07, "TTG" => 0.13,
      "CTT" => 0.13, "CTC" => 0.20, "CTA" => 0.07, "CTG" => 0.40,
      "ATT" => 0.36, "ATC" => 0.48, "ATA" => 0.16, "ATG" => 1.00,
      "GTT" => 0.18, "GTC" => 0.24, "GTA" => 0.11, "GTG" => 0.47,
      "TCT" => 0.18, "TCC" => 0.22, "TCA" => 0.15, "TCG" => 0.06,
      "AGT" => 0.15, "AGC" => 0.24,
      "CCT" => 0.28, "CCC" => 0.33, "CCA" => 0.27, "CCG" => 0.11,
      "ACT" => 0.24, "ACC" => 0.36, "ACA" => 0.28, "ACG" => 0.12,
      "GCT" => 0.26, "GCC" => 0.40, "GCA" => 0.23, "GCG" => 0.11,
      "TAT" => 0.43, "TAC" => 0.57, "TAA" => 0.28, "TAG" => 0.20, "TGA" => 0.52,
      "CAT" => 0.41, "CAC" => 0.59, "CAA" => 0.25, "CAG" => 0.75,
      "AAT" => 0.46, "AAC" => 0.54, "AAA" => 0.42, "AAG" => 0.58,
      "GAT" => 0.46, "GAC" => 0.54, "GAA" => 0.42, "GAG" => 0.58,
      "TGT" => 0.45, "TGC" => 0.55, "TGG" => 1.00,
      "CGT" => 0.08, "CGC" => 0.19, "CGA" => 0.11, "CGG" => 0.21,
      "AGA" => 0.20, "AGG" => 0.20,
      "GGT" => 0.16, "GGC" => 0.34, "GGA" => 0.25, "GGG" => 0.25
    }.freeze

    # Amino acid to the codons that encode it, in registry order.
    BY_AMINO_ACID = CODONS.each_with_object({}) do |(codon, amino), table|
      (table[amino] ||= []) << codon
    end.transform_values(&:freeze).freeze

    # The three stop codons.
    STOP_CODONS = BY_AMINO_ACID.fetch("*")

    module_function

    # :call-seq:
    #   translate(sequence, frame: 0) -> string
    #
    # Translates +sequence+ from +frame+ (0, 1 or 2) until the bases run out.
    # A trailing partial codon is dropped. A codon holding an ambiguity code
    # translates to +X+ rather than raising, because reference sequences do
    # carry +N+.
    def translate(sequence, frame: 0)
      text = sequence.to_s.upcase
      raise SequenceError, "frame must be 0, 1 or 2" unless [0, 1, 2].include?(frame)

      codons(text, frame: frame).map { |codon| CODONS.fetch(codon, "X") }.join
    end

    # The whole codons of +sequence+ read from +frame+, as an Array of Strings.
    def codons(sequence, frame: 0)
      text = sequence.to_s.upcase[frame..] || ""
      text.chars.each_slice(3).filter_map { |slice| slice.join if slice.length == 3 }
    end

    # The amino acid +codon+ encodes, or +nil+ when it is not a whole codon of
    # unambiguous bases.
    def amino_acid(codon) = CODONS[codon.to_s.upcase]

    # True when +codon+ is one of the three stop codons.
    def stop?(codon) = STOP_CODONS.include?(codon.to_s.upcase)

    # :call-seq:
    #   synonyms(codon) -> array
    #
    # The other codons for the same amino acid, most used in human coding
    # sequences first. An unknown codon has no synonyms.
    def synonyms(codon)
      key = codon.to_s.upcase
      amino = CODONS[key]
      return [] if amino.nil?

      BY_AMINO_ACID.fetch(amino).reject { |other| other == key }
                   .sort_by { |other| -usage(other) }
    end

    # How often +codon+ is used among the synonyms of its amino acid in human
    # coding sequences, 0.0 for an unknown codon.
    def usage(codon) = HUMAN_USAGE.fetch(codon.to_s.upcase, 0.0)

    # The most used human codon for +amino+, or +nil+ for an unknown letter.
    def preferred(amino)
      BY_AMINO_ACID[amino.to_s.upcase]&.max_by { |codon| usage(codon) }
    end
  end
end
