# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

module RbBioLab
  module Parameters
    # The validation, modelling, notebook and translational parameters.
    module Laboratory
      # Measured data read back from the bench.
      VALIDATION = [
        { key: :fastq, flag: "--fastq", arg: "PATH", kind: :file,
          help: "reads of an edited amplicon" },
        { key: :amplicon, flag: "--amplicon", arg: "SEQ", kind: :bases,
          help: "the amplicon's bases" },
        { key: :window, flag: "--window", arg: "N", kind: :integer,
          help: "quantification half-window" },
        { key: :control, flag: "--control", arg: "PATH", kind: :file,
          help: "control Sanger trace" },
        { key: :trace, flag: "--trace", arg: "PATH", kind: :file, help: "edited Sanger trace" },
        { key: :bands, flag: "--bands", arg: "A,B,C", kind: :float_list,
          help: "band intensities, parent first" },
        { key: :enzyme, flag: "--enzyme", arg: "NAME", kind: :text, help: "t7e1 or surveyor" },
        { key: :assay, flag: "--assay", arg: "NAME", kind: :text,
          help: "off-target assay the table came from" },
        { key: :table, flag: "--table", arg: "PATH", kind: :file, help: "assay table to import" }
      ].freeze

      # The groups and readouts of a functional measurement.
      READOUT = [
        { key: :expression, flag: "--expression", arg: "LIST", kind: :float_pairs,
          help: "GENE=FOLD pairs" },
        { key: :viability, flag: "--viability", arg: "F", kind: :float,
          help: "surviving fraction" },
        { key: :edited, flag: "--edited", arg: "LIST", kind: :float_list,
          help: "edited group values" },
        { key: :control_values, flag: "--control-values", arg: "LIST", kind: :float_list,
          help: "control group values" },
        { key: :readout, flag: "--readout", arg: "NAME", kind: :choice,
          choices: %w[expression protein phenotype single_cell], default: "expression",
          help: "expression, protein, phenotype or single_cell" }
      ].freeze

      # Structures, energetics and kinetics.
      MODEL = [
        { key: :file, flag: "--file", arg: "PATH", kind: :file, help: "a PDB or mmCIF file" },
        { key: :pdb, flag: "--pdb", arg: "ID", kind: :text, help: "fetch this PDB entry" },
        { key: :uniprot, flag: "--uniprot", arg: "ID", kind: :text,
          help: "fetch this AlphaFold model" },
        { key: :engine, flag: "--engine", arg: "NAME", kind: :choice, choices: %w[gromacs openmm],
          default: "gromacs", help: "gromacs or openmm" },
        { key: :length, flag: "--length", arg: "NS", kind: :integer,
          help: "simulation length in ns" },
        { key: :mode, flag: "--mode", arg: "NAME", kind: :choice,
          choices: %w[chains element confidence], default: "chains",
          help: "chains, element or confidence" }
      ].freeze

      # The notebook: protocols, consent records, pipelines and trails.
      LAB = [
        { key: :project, flag: "--project", arg: "PATH", kind: :file, help: "a project file" },
        { key: :experiment, flag: "--experiment", arg: "ID", kind: :text,
          help: "an experiment in the project" },
        { key: :protocol, flag: "--protocol", arg: "PATH", kind: :file,
          help: "a protocol file, as JSON" },
        { key: :revise, flag: "--revise", arg: "PATH", kind: :file,
          help: "a protocol file the new version replaces" },
        { key: :inventory, flag: "--inventory", arg: "PATH", kind: :file,
          help: "an inventory file, as JSON" },
        { key: :consent, flag: "--consent", arg: "PATH", kind: :file,
          help: "a consent record, as JSON" },
        # Which kind of study this is decides which committee reviews it, so
        # the window will not choose: left alone it says nothing and the kind
        # is worked out from the design.
        { key: :study, flag: "--study", arg: "NAME", kind: :choice,
          choices: [Parameters::NOT_STATED, "laboratory", "human_material",
                    "clinical_trial"].freeze,
          default: Parameters::NOT_STATED,
          help: "laboratory, human_material or clinical_trial" },
        { key: :documents, flag: "--documents", arg: "LIST", kind: :list,
          help: "documents already written" },
        { key: :host, flag: "--host", arg: "NAME", kind: :text,
          help: "the host the work is done in" },
        { key: :release, flag: "--release", kind: :flag,
          help: "the organism leaves the laboratory" },
        { key: :audit, flag: "--audit", arg: "PATH", kind: :file, help: "a sealed audit trail" },
        { key: :seal, flag: "--seal", kind: :flag,
          help: "seal the trail instead of verifying one" }
      ].freeze

      # The inventory item, the passages and the containers a run was in.
      LAB_ITEM = [
        { key: :item, flag: "--item", arg: "NAME", kind: :text, help: "an inventory item" },
        { key: :kind, flag: "--kind", arg: "NAME", kind: :text,
          help: "the item's kind, or a pipeline's name" },
        # The workflow runner a pipeline is written for. +--engine+ is the
        # molecular-dynamics engine and offers neither of these.
        { key: :workflow_engine, flag: "--workflow-engine", arg: "NAME", kind: :choice,
          choices: %w[nextflow snakemake], default: "nextflow",
          help: "nextflow or snakemake, the runner the files are written for" },
        { key: :amount, flag: "--amount", arg: "N", kind: :float,
          help: "an amount to add or consume" },
        { key: :unit, flag: "--unit", arg: "NAME", kind: :text, help: "the amount's unit" },
        { key: :location, flag: "--location", arg: "TEXT", kind: :text,
          help: "where the item is kept" },
        { key: :lot, flag: "--lot", arg: "TEXT", kind: :text, help: "the item's lot" },
        { key: :expires_on, flag: "--expires", arg: "DATE", kind: :text,
          help: "a reagent's expiry date" },
        { key: :consume, flag: "--consume", kind: :flag,
          help: "take the amount out instead of adding" },
        { key: :passages, flag: "--passages", arg: "LIST", kind: :float_list,
          help: "split ratios, after the starting passage" },
        { key: :passage, flag: "--passage", arg: "N", kind: :integer,
          help: "the passage a vial was thawed at" },
        { key: :containers, flag: "--containers", arg: "LIST", kind: :pairs,
          help: "TOOL=IMAGE@sha256:... pairs" }
      ].freeze

      # The translational path: milestones, gates, models, studies and money.
      TRANSLATIONAL = [
        { key: :milestone, flag: "--milestone", arg: "NAME", kind: :text,
          help: "a milestone of the translational path" },
        { key: :evidence_file, flag: "--evidence-file", arg: "PATH", kind: :file,
          help: "evidence for a gate, as JSON" },
        { key: :models, flag: "--models", arg: "LIST", kind: :list,
          help: "animal models in the programme" },
        { key: :question, flag: "--question", arg: "NAME", kind: :choice,
          choices: %w[engraftment phenotype immunity anatomy],
          help: "engraftment, phenotype, immunity or anatomy" },
        { key: :cells, flag: "--cells", arg: "NAME", kind: :text,
          help: "the cells that are edited" },
        { key: :expanded, flag: "--expanded", kind: :flag,
          help: "the cells are expanded in culture" },
        { key: :local, flag: "--local", kind: :flag,
          help: "the product is given locally, not systemically" },
        { key: :quotes, flag: "--quotes", arg: "PATH", kind: :file,
          help: "quoted costs per milestone, as JSON" },
        { key: :held, flag: "--held", arg: "LIST", kind: :list,
          help: "dossier documents already written" },
        { key: :serial, flag: "--serial", kind: :flag,
          help: "run the milestones one after another" }
      ].freeze

      # The project's own record: the constructs and experiments it holds, and
      # where the reference cache sits.
      RECORD = [
        { key: :construct, flag: "--construct", arg: "NAME", kind: :text,
          help: "a construct in the project, by name or id" },
        { key: :title, flag: "--title", arg: "TEXT", kind: :text,
          help: "an experiment's title" },
        { key: :notes, flag: "--notes", arg: "TEXT", kind: :text,
          help: "a note kept with the record" },
        { key: :cache_dir, flag: "--cache-dir", arg: "PATH", kind: :text,
          help: "where reference data is cached" }
      ].freeze

      # How a command's answer is printed.
      OUTPUT = [
        { key: :json, flag: "--json", kind: :flag, default: false, preset: true, help: "emit JSON" }
      ].freeze

      # Every parameter declared here.
      ALL = (VALIDATION + READOUT + MODEL + LAB + LAB_ITEM + TRANSLATIONAL + RECORD +
             OUTPUT).freeze
    end
  end
end
