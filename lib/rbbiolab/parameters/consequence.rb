# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

module RbBioLab
  module Parameters
    # The inputs the consequence modules take, added in v2.7.0.
    #
    # Several flags are reused rather than declared again: +--fasta+ and
    # +--cut-site+ from the sequence group, +--chromosome+, +--start+ and
    # +--stop+ for the edited region, +--position+ for a residue or a base,
    # +--promoter+ from the construct group for the promoter a cassette runs
    # under, and +--gene+ where the answer is about one gene.
    #
    # +--domains+ already names a BED file of contact domains in the epigenome
    # group, so the protein's own domain table is +--protein-domains+: two
    # meanings behind one flag is how two front ends start answering different
    # questions.
    module Consequence
      # The transcript, and what the allele did to it.
      TRANSCRIPT = [
        { key: :allele, flag: "--allele", arg: "PATH", kind: :file,
          help: "the edited coding sequence, as FASTA or plain text" },
        { key: :junctions, flag: "--junctions", arg: "LIST", kind: :list,
          help: "exon-exon junction positions in the coding sequence, comma-separated" },
        { key: :intronless, flag: "--intronless", kind: :flag,
          help: "the transcript has no exon-exon junction, which escapes decay" },
        { key: :protein_domains, flag: "--protein-domains", arg: "PATH", kind: :file,
          help: "the protein's domain table as NAME,ROLE,FROM,TO per line" },
        { key: :residues_kept, flag: "--residues-kept", arg: "N", kind: :integer,
          help: "length of the surviving product, in residues" }
      ].freeze

      # A base editor's window, read as changes to the protein.
      BYSTANDERS = [
        { key: :edits, flag: "--edits", arg: "LIST", kind: :list,
          help: "edited positions as POSITION:BASE, comma-separated" },
        { key: :intended, flag: "--intended", arg: "LIST", kind: :list,
          help: "the positions you asked for; everything else is a bystander" }
      ].freeze

      # Where a cassette lands and what holds its expression.
      CASSETTE = [
        # A choice with a declared default, because an empty integration site
        # cannot be guessed and a dropdown's first entry would answer AAVS1 for
        # a user who never touched it.
        { key: :site, flag: "--site", arg: "NAME", kind: :choice, default: "aavs1",
          choices: %w[aavs1 rosa26 clybl endogenous heterochromatin random],
          help: "integration site, default aavs1" },
        { key: :cassette, flag: "--cassette", arg: "PATH", kind: :file,
          help: "the transgene's own sequence, so its CpG density is counted" },
        { key: :protections, flag: "--protections", arg: "LIST", kind: :list,
          help: "protective elements included: cHS4, UCOE or SMAR" }
      ].freeze
    end
  end
end
