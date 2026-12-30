# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

module RbBioLab
  module Parameters
    # The inputs the analysis-pipeline modules take, added in v2.10.0.
    #
    # Reused rather than declared again: +--proteome+ for the reference the
    # user downloaded, +--output+ for where a database is written,
    # +--containers+ for the image pins, and +--engine+ for the workflow engine.
    #
    # +--alleles+ is not +--allele+: the consequence module's +--allele+ is one
    # edited coding sequence, and this one is the file of predicted products
    # that goes into the search database.
    module Analysis
      # The programs, and which stage is being asked about.
      TOOLING = [
        { key: :stage, flag: "--stage", arg: "NAME", kind: :text,
          help: "one stage of the analysis, e.g. spectrum_search or differential_methylation" },
        { key: :tool, flag: "--tool", arg: "NAME", kind: :text,
          help: "one program, e.g. sage or metilene" },
        { key: :licensed, flag: "--licensed", arg: "LIST", kind: :list,
          help: "programs you have licensed yourself, comma-separated; nothing else may " \
                "name them" },
        { key: :workflow, flag: "--workflow", arg: "NAME", kind: :text,
          help: "one epigenetics workflow, e.g. methylation or contacts" }
      ].freeze

      # The search database, which is this version's own work.
      DATABASE = [
        { key: :alleles, flag: "--alleles", arg: "PATH", kind: :file,
          help: "the predicted edit products, as FASTA or one coding sequence per record" },
        { key: :patient_alleles, flag: "--patient-alleles", arg: "PATH", kind: :file,
          help: "the patient's own non-reference alleles; stays in the local project store" },
        { key: :database, flag: "--database", arg: "PATH", kind: :save,
          help: "where to write the search database" },
        { key: :label, flag: "--label", arg: "TEXT", kind: :text,
          help: "a label written into each variant's identifier, e.g. the project's name" },
        # A declared default, because a dropdown with nothing chosen would
        # answer for the user and DDA is the mode with an open route.
        { key: :acquisition, flag: "--acquisition", arg: "MODE", kind: :choice, default: "dda",
          choices: %w[dda dia prm tmt], help: "acquisition mode, default dda" }
      ].freeze

      # What a repeatable run has to record.
      RECORDING = [
        { key: :images, flag: "--images", arg: "PAIRS", kind: :pairs,
          help: "tool=image@sha256:… pairs, pinned by digest" },
        { key: :parameters_file, flag: "--parameters", arg: "PATH", kind: :file,
          help: "the parameter file the run used, which the record keeps itself" },
        { key: :basecaller, flag: "--basecaller", arg: "TEXT", kind: :text,
          help: "the basecalling model and version, for a long-read run" }
      ].freeze
    end
  end
end
