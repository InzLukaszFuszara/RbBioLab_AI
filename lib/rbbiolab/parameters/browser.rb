# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

module RbBioLab
  module Parameters
    # The inputs the genome browser takes, added in v3.0.0.
    #
    # Reused rather than declared again: +--cell-type+ for the biosample every
    # track belongs to, +--locus+ for the range a view shows, +--position+ for
    # the target a reach panel is centred on, +--genes+ and +--loops+ for the
    # features drawn over a contact matrix, +--pdb+ and +--variants+ for the
    # structure view, +--length+ and +--domains+ for the protein ruler, and
    # +--output+ for where a frame is written.
    #
    # The matching window of a spectrum is +--mass-tolerance+, because
    # +--tolerance+ already means the viability tolerance of a passage.
    module Browser
      # The tracks a frame carries.
      TRACKS = [
        { key: :layers, flag: "--layers", arg: "PAIRS", kind: :pairs,
          help: "kind=start-stop:value entries, e.g. " \
                "accessibility=5226000-5226400:0.8,guides=5226100-5226123" },
        { key: :reads, flag: "--reads", arg: "LIST", kind: :list,
          help: "one string per read, 1 methylated, 0 unmethylated, . not covered" },
        { key: :positions, flag: "--positions", arg: "LIST", kind: :integer_list,
          help: "the CpG positions the reads are called at, comma-separated" }
      ].freeze

      # The contact matrix and what is drawn over it.
      CONTACTS = [
        { key: :matrix, flag: "--matrix", arg: "ROWS", kind: :list,
          help: "one row per bin, values separated by |, e.g. 1|0.7,0.7|1" },
        { key: :bins, flag: "--bins", arg: "LIST", kind: :integer_list,
          help: "the first coordinate of each matrix bin, comma-separated" },
        { key: :bin_size, flag: "--bin-size", arg: "BASES", kind: :integer,
          help: "the bin size the matrix was called at, in bases" },
        { key: :boundaries, flag: "--boundaries", arg: "LIST", kind: :integer_list,
          help: "domain boundary coordinates, comma-separated" },
        { key: :arcs, flag: "--arcs", arg: "LIST", kind: :list,
          help: "loops to draw as arcs, as start-stop spans, comma-separated" },
        { key: :reach_genes, flag: "--reach-genes", arg: "PAIRS", kind: :pairs,
          help: "name=start-stop pairs for the genes within reach panel" }
      ].freeze

      # The residues a view marks, and the protein ruler and spectrum beneath
      # it. The flags here are declared rather than reused wherever the existing
      # one means a file: +--variants+ takes the patient's VCF, +--genes+ a
      # BED6, +--domains+ a BED of contact domains, +--loops+ a BEDPE and
      # +--pdb+ an entry to fetch, while these views are typed into by hand.
      # A second meaning for one flag is a bug, not a shortcut.
      FEATURES = [
        { key: :variant_residues, flag: "--variant-residues", arg: "LIST", kind: :list,
          help: "variants to draw on the structure, as residue, chain:residue or " \
                "chain:residue:label, comma-separated" },
        { key: :structure_file, flag: "--structure-file", arg: "PATH", kind: :file,
          help: "the PDB or mmCIF file to draw the variants on" },
        { key: :residue_count, flag: "--residue-count", arg: "N", kind: :integer,
          help: "the protein's length in residues, for the linear view" },
        { key: :ruler_domains, flag: "--ruler-domains", arg: "PAIRS", kind: :pairs,
          help: "name=start-stop pairs for the domains on the protein ruler" },
        { key: :ptms, flag: "--ptms", arg: "LIST", kind: :integer_list,
          help: "residue positions reported as modified, comma-separated" },
        { key: :epitopes, flag: "--epitopes", arg: "LIST", kind: :list,
          help: "epitope spans in residues, e.g. 101-115,220-234" },
        { key: :coverage, flag: "--coverage", arg: "LIST", kind: :list,
          help: "residue spans the run's peptides covered, e.g. 40-120,300-480" },
        { key: :edit_region, flag: "--edit-region", arg: "SPAN", kind: :text,
          help: "the residues the edit changes, e.g. 121-180" },
        { key: :peaks, flag: "--peaks", arg: "LIST", kind: :list,
          help: "spectrum peaks as mz|intensity pairs, e.g. 147.1128|2400,262.1397|900" },
        { key: :peptide, flag: "--peptide", arg: "SEQUENCE", kind: :text,
          help: "the peptide the spectrum is annotated against" },
        { key: :charge, flag: "--charge", arg: "NUMBER", kind: :integer,
          help: "the charge the ion ladder is calculated at, default 1" },
        { key: :mass_tolerance, flag: "--mass-tolerance", arg: "DALTONS", kind: :float,
          help: "the matching window in daltons, default 0.02" }
      ].freeze
    end
  end
end
