# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

module RbBioLab
  module Parameters
    # The inputs the epigenome modules take, added in v2.1.0.
    #
    # Three are reused rather than declared again: +--cell-type+ from the target
    # group, because "which cells is this about" is the same question there and
    # here; +--chromosome+ from the sequence group; and +--assay+ from the
    # laboratory group. A second declaration of a flag is how two front ends
    # start asking for different things, which is what this table exists to
    # prevent. +--track+ is a file the user fetched themselves: no chromatin
    # data ships with the application, so every command here reads the user's
    # own download or cache.
    module Epigenome
      # Where a measurement comes from and which part of the genome it is about.
      TRACK = [
        { key: :track, flag: "--track", arg: "PATH", kind: :file,
          help: "BED, bedGraph or narrowPeak file with the measurement" },
        { key: :start, flag: "--start", arg: "N", kind: :integer,
          help: "first base of the region, 1-based inclusive" },
        { key: :stop, flag: "--stop", arg: "N", kind: :integer,
          help: "last base of the region, 1-based inclusive" },
        # Free text rather than a choice on purpose: a dropdown has a first
        # entry selected, so an optional biosample field would quietly answer
        # "HEK293" for a user who left it alone. Empty means "the same cells
        # the question is about".
        { key: :track_cell_type, flag: "--track-cell-type", arg: "NAME", kind: :text,
          help: "biosample the track was measured in, when it is not the one asked about" },
        { key: :tracks, flag: "--tracks", arg: "PATHS", kind: :list,
          help: "several mark tracks, comma-separated, as NAME=PATH" }
      ].freeze

      # What the guide designer reads when it ranks for chromatin as well as
      # for sequence (v2.2.0). Each file is the user's own; the cell type comes
      # from --cell-type, which the designer refuses to do without.
      DESIGN = [
        { key: :accessibility, flag: "--accessibility", arg: "PATH", kind: :file,
          help: "ATAC-seq or DNase-seq peaks to read the candidates against" },
        { key: :nucleosome, flag: "--nucleosome", arg: "PATH", kind: :file,
          help: "nucleosome calls, to place the cut site against the dyad" },
        { key: :methylation_track, flag: "--methylation-track", arg: "PATH", kind: :file,
          help: "per-CpG methylation, to read the protospacer and the PAM" },
        { key: :sequence_start, flag: "--sequence-start", arg: "N", kind: :integer,
          help: "genome position of the first base of the sequence, 1-based" }
      ].freeze

      # Methylation, its coverage and the comparison a difference is read from.
      METHYLATION = [
        { key: :coverage_column, flag: "--coverage-column", arg: "N", kind: :integer,
          help: "column holding the read count at each CpG, counted from 0" },
        { key: :compare, flag: "--compare", arg: "PATH", kind: :file,
          help: "second methylation track, to report where the two differ" },
        { key: :compare_cell_type, flag: "--compare-cell-type", arg: "NAME", kind: :text,
          help: "biosample the second track was measured in, if not the same" },
        { key: :minimum_difference, flag: "--minimum-difference", arg: "F", kind: :float,
          default: 0.2, help: "smallest difference to report, 0.2 is 20 points" },
        { key: :clock, flag: "--clock", arg: "NAME", kind: :choice, choices: :clocks,
          help: "methylation clock whose output is being reported" },
        { key: :clock_value, flag: "--clock-value", arg: "F", kind: :float,
          help: "the number the user's own pipeline produced for that clock" }
      ].freeze

      # The three-dimensional annotation and the links read against it.
      ARCHITECTURE = [
        { key: :domains, flag: "--domains", arg: "PATH", kind: :file,
          help: "BED file of called contact domains or TADs" },
        { key: :ctcf, flag: "--ctcf", arg: "PATH", kind: :file,
          help: "BED6 file of CTCF motifs, strand required" },
        { key: :loops, flag: "--loops", arg: "PATH", kind: :file,
          help: "BEDPE file of called loops" },
        { key: :from_position, flag: "--from-position", arg: "N", kind: :integer,
          help: "first position to relate, 1-based" },
        { key: :to_position, flag: "--to-position", arg: "N", kind: :integer,
          help: "second position to relate, 1-based" },
        { key: :links, flag: "--links", arg: "PATH", kind: :file,
          help: "element-to-gene links: element, gene and where there is one a score" },
        { key: :link_method, flag: "--link-method", arg: "NAME", kind: :choice,
          choices: :link_methods, default: "abc",
          help: "how the links were established, which sets their evidence level" },
        { key: :element, flag: "--element", arg: "LOCUS", kind: :text,
          help: "one element, to list what it is linked to" }
      ].freeze

      # Epigenome editing as a modality of its own (v2.3.0). +--effector+ is
      # not declared here: the construct group already declares it, and one
      # concept with two declarations is how two front ends start asking for
      # different things. It stays free text rather than becoming a dropdown
      # because two registries answer to it — this version's catalogue and the
      # older CRISPRa/CRISPRi planner — and a dropdown that silently selects
      # its first entry would pick one of them for the user.
      EDITING = [
        { key: :annotation, flag: "--annotation", arg: "PATH", kind: :file,
          help: "BED6 file of annotated transcription start sites" },
        { key: :cage, flag: "--cage", arg: "PATH", kind: :file,
          help: "CAGE start sites with tag counts, measured in one biosample" },
        { key: :start_site, flag: "--start-site", arg: "N", kind: :integer,
          help: "use this start site, 1-based, instead of one read from a file" },
        { key: :panel, flag: "--panel", arg: "N", kind: :integer,
          help: "guides spread across the window instead of the best few" },
        { key: :enhancer, flag: "--enhancer", arg: "LOCUS", kind: :text,
          help: "aim at this element instead of the promoter, as chr:start-stop" },
        { key: :outside_window, flag: "--outside-window", kind: :flag,
          help: "list candidates outside the effector window as well" }
      ].freeze

      # Writing and erasing a mark, and the off-target question this modality
      # has of its own (v2.4.0). +--genes+ is an annotation of start sites, read
      # so that the genes inside a mark's spread or inside a contact domain can
      # be listed without being asked for: a neighbour nobody asked about is
      # the neighbour that gets missed. +--position+ is not declared again
      # here: the sequence group already declares it, and one concept with two
      # declarations is how two front ends start asking for different things.
      MARKS = [
        { key: :writer, flag: "--writer", arg: "NAME", kind: :text,
          help: "writer or eraser, e.g. CRISPRoff, TET1-CD, EZH2, LSD1" },
        { key: :genes, flag: "--genes", arg: "PATH", kind: :file,
          help: "BED6 file of start sites, to list the genes inside the intervention" },
        { key: :tolerance, flag: "--tolerance", arg: "N", kind: :integer,
          help: "mismatches a binding site may carry, wider than for cutting" },
        { key: :promoter_window, flag: "--promoter-window", arg: "N", kind: :integer,
          default: 1_000,
          help: "how close a binding site must be to a start site to count as at a promoter" }
      ].freeze

      # The proteome reference layer (v2.5.0). Every one of these is a file the
      # user fetched themselves: no proteomics database ships here, and the
      # +proteome+ command states each source's terms before a fetch.
      #
      # Three flags are reused rather than declared again: +--kind+ from the
      # laboratory group, +--tissue+ from the construct group, and +--links+
      # stays what the regulatory layer declared it to be, so STRING's file is
      # +--associations+ — which is the more honest name for it anyway, since a
      # STRING score is an association and not a measured link.
      PROTEOME = [
        { key: :entry, flag: "--entry", arg: "PATH", kind: :file,
          help: "a UniProt entry as JSON, or a UniProt tab-separated export" },
        { key: :protein, flag: "--protein", arg: "ID", kind: :text,
          help: "the protein to answer about, by its identifier in the files given" },
        { key: :abundance, flag: "--abundance", arg: "PATH", kind: :file,
          help: "a PaxDb abundance file" },
        { key: :localisation, flag: "--localisation", arg: "PATH", kind: :file,
          help: "a Human Protein Atlas subcellular-location export" },
        { key: :associations, flag: "--associations", arg: "PATH", kind: :file,
          help: "a STRING detailed links file, scored per channel" },
        { key: :interactions, flag: "--interactions", arg: "PATH", kind: :file,
          help: "a BioGRID export, one row per experiment" },
        { key: :complexes, flag: "--complexes", arg: "PATH", kind: :file,
          help: "a CORUM export of characterised complexes" },
        { key: :minimum_score, flag: "--minimum-score", arg: "F", kind: :float, default: 0.4,
          help: "smallest STRING combined score to keep" }
      ].freeze
    end
  end
end
