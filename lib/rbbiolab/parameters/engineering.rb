# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

module RbBioLab
  module Parameters
    # The inputs the effector-engineering module takes, added in v2.6.0.
    #
    # Six flags are reused rather than declared again: +--nuclease+ from the
    # sequence group, because the enzyme a fusion is built around is the same
    # enzyme a guide is designed for; +--effector+ and +--linker+ from the
    # construct group; +--position+ for the residue a split falls at; +--delivery+
    # for the route the cargo budget is read against, which is a free-text
    # field rather than a dropdown because an empty one has to mean "every
    # route it fits", and a dropdown's first entry would answer "AAV" for a
    # user who never touched it; and +--keep+ for
    # the codons the optimiser must not touch.
    #
    # +--residues+ and +--coding+ are the user's own files. No protein sequence
    # and no coding sequence of anyone's editor ships with this application, so
    # every command that needs one reads it from a path.
    module Engineering
      # The layout of a fusion, and what it costs to deliver.
      FUSION = [
        { key: :domain, flag: "--domain", arg: "NAME", kind: :text,
          help: "one catalogued domain to describe, by name" },
        { key: :tags, flag: "--tags", arg: "LIST", kind: :list,
          help: "epitope tags to include, comma-separated" },
        { key: :control_method, flag: "--control-method", arg: "NAME", kind: :text,
          help: "a control domain to build in, e.g. dTAG" },
        # Deliberately a flag and not a two-choice dropdown: an optional
        # dropdown has its first entry selected, so a window would silently
        # answer "effector first" for a user who never touched the field, and
        # domain order changes activity.
        { key: :effector_first, flag: "--effector-first", kind: :flag,
          help: "place the effector N-terminal to the enzyme instead of C-terminal" }
      ].freeze

      # Splitting an editor across two vectors.
      SPLIT = [
        { key: :intein, flag: "--intein", arg: "NAME", kind: :choice, default: "Npu DnaE",
          choices: ["Npu DnaE", "Cfa DnaE"], help: "split intein, default Npu DnaE" }
      ].freeze

      # The editor's own protein and coding sequence, both from the user's files.
      SEQUENCES = [
        { key: :residues, flag: "--residues", arg: "PATH", kind: :file,
          help: "the fusion's amino-acid sequence, as FASTA or plain text" },
        { key: :coding, flag: "--coding", arg: "PATH", kind: :file,
          help: "the editor's coding sequence, as FASTA or plain text" },
        { key: :upstream, flag: "--upstream", arg: "BASES", kind: :bases,
          help: "bases in front of the start codon, for the Kozak context" },
        { key: :buffer_ph, flag: "--buffer-ph", arg: "F", kind: :float, default: 7.4,
          help: "pH the charge is reported at, default 7.4" },
        { key: :duration, flag: "--duration", arg: "N", kind: :integer,
          help: "hours the editor is meant to be present" }
      ].freeze
    end
  end
end
