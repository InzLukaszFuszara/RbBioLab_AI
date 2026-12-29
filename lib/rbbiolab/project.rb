# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require "json"
require "securerandom"
require "time"
require_relative "errors"
require_relative "safety/gate"

module RbBioLab
  # A design project and the graph it owns:
  # <b>project → construct → experiment → raw data → conclusion</b>.
  #
  #   project = RbBioLab::Project.new(name: "HBB correction", gene: "HBB")
  #   project.add_construct(name: "pX458-HBB-g3", kind: :plasmid)
  #   project.save("hbb.rbbiolab.json")
  #
  # Persistence is JSON with a schema version, so a file written by one version
  # can be migrated by a later one. Patient variant files are referenced by path
  # and never copied into the project file, which keeps genetic data in the local
  # store (see KNOWLEDGE.md §5).
  class Project
    # Schema version written into every project file.
    SCHEMA_VERSION = 2

    # [String] stable identifier.
    attr_reader :id
    # [String] project name shown in the dashboard.
    attr_accessor :name
    # [String, nil] the target gene symbol.
    attr_accessor :gene
    # [Hash] free-form design description handed to the safety gate.
    attr_reader :design
    # [Array<Hash>] constructs, each with an :id, :name and :kind.
    attr_reader :constructs
    # [Array<Hash>] experiments, each linked to a construct and to data files.
    attr_reader :experiments
    # [Array<Hash>] append-only audit trail.
    attr_reader :audit
    # [Time] creation time, UTC.
    attr_reader :created_at

    # :call-seq:
    #   Project.new(name:, gene: nil, design: {}) -> project
    #
    # A new, empty project. +design+ is passed to the safety gate by
    # #safety_verdict and by every method that advances the workflow.
    def initialize(name:, gene: nil, design: {}, id: nil, created_at: nil)
      @id = id || SecureRandom.uuid
      @name = name
      @gene = gene
      @design = { gene: gene }.merge(design)
      @constructs = []
      @experiments = []
      @audit = []
      @created_at = created_at || Time.now.utc
      record(:project_created, name: name, gene: gene)
    end

    # :call-seq:
    #   safety_verdict -> Safety::Verdict
    #
    # Evaluates the project's design against the safety gate without raising.
    def safety_verdict = Safety::Gate.evaluate(@design)

    # :call-seq:
    #   add_construct(name:, kind:, sequence: nil, notes: nil) -> hash
    #
    # Adds a construct. The safety gate runs first: a refused design cannot
    # produce a construct, which is what makes the gate part of the workflow
    # rather than a report beside it. Raises SafetyRefusal on a refusal.
    def add_construct(name:, kind:, sequence: nil, notes: nil)
      verdict = Safety::Gate.enforce!(@design)
      construct = {
        id: SecureRandom.uuid, name: name, kind: kind.to_sym,
        sequence: sequence&.to_s, notes: notes, created_at: Time.now.utc.iso8601
      }
      @constructs << construct
      record(:construct_added, construct_id: construct[:id], name: name,
                               safety_status: verdict.status, flags: verdict.flags)
      construct
    end

    # :call-seq:
    #   add_experiment(construct_id:, title:, protocol: nil) -> hash
    #
    # Registers an experiment against a construct. Raises Error when the
    # construct is unknown.
    def add_experiment(construct_id:, title:, protocol: nil)
      unless @constructs.any? { |c| c[:id] == construct_id }
        raise Error, "unknown construct #{construct_id.inspect}"
      end

      experiment = {
        id: SecureRandom.uuid, construct_id: construct_id, title: title,
        protocol: protocol, data: [], conclusion: nil,
        created_at: Time.now.utc.iso8601
      }
      @experiments << experiment
      record(:experiment_added, experiment_id: experiment[:id], title: title)
      experiment
    end

    # :call-seq:
    #   attach_data(experiment_id:, path:, kind:, checksum: nil) -> hash
    #
    # Links a raw-data file to an experiment by path. The file itself is not
    # copied into the project.
    def attach_data(experiment_id:, path:, kind:, checksum: nil)
      experiment = find_experiment(experiment_id)
      entry = { path: path.to_s, kind: kind.to_sym, checksum: checksum,
                attached_at: Time.now.utc.iso8601 }
      experiment[:data] << entry
      record(:data_attached, experiment_id: experiment_id, path: path.to_s, kind: kind)
      entry
    end

    # :call-seq:
    #   conclude(experiment_id:, text:) -> hash
    #
    # Records the conclusion of an experiment, closing the
    # project → construct → experiment → data → conclusion chain.
    def conclude(experiment_id:, text:)
      experiment = find_experiment(experiment_id)
      experiment[:conclusion] = { text: text, recorded_at: Time.now.utc.iso8601 }
      record(:conclusion_recorded, experiment_id: experiment_id)
      experiment[:conclusion]
    end

    # :call-seq:
    #   trace(experiment_id) -> hash
    #
    # The whole chain for one experiment, for a report or the dashboard.
    def trace(experiment_id)
      experiment = find_experiment(experiment_id)
      construct = @constructs.find { |c| c[:id] == experiment[:construct_id] }
      {
        project: { id: @id, name: @name, gene: @gene },
        construct: construct,
        experiment: experiment.except(:data),
        data: experiment[:data],
        conclusion: experiment[:conclusion],
        statement: Safety::RESEARCH_USE_ONLY
      }
    end

    # Hash form written to disk by #save.
    def to_h
      {
        schema_version: SCHEMA_VERSION, written_by: RbBioLab::VERSION,
        id: @id, name: @name, gene: @gene,
        design: @design, constructs: @constructs, experiments: @experiments,
        audit: @audit, created_at: @created_at.iso8601
      }
    end

    # :call-seq:
    #   save(path) -> path
    #
    # Writes the project as pretty-printed JSON and returns +path+.
    def save(path)
      File.write(path, "#{JSON.pretty_generate(to_h)}\n")
      path
    end

    # :call-seq:
    #   Project.load(path) -> project
    #
    # Reads a project file, upgrading one written by an older version of
    # RbBioLab AI on the way in and recording that it did. Raises FormatError
    # for a file written by a *newer* version, which this one cannot read
    # without dropping what it does not know about.
    def self.load(path)
      upgrade = Upgrade.apply(JSON.parse(File.read(path), symbolize_names: true))
      project = allocate
      project.send(:restore, upgrade.data)
      project.send(:record_upgrade, upgrade) if upgrade.upgraded?
      project
    end

    private

    # Rebuilds a project from parsed JSON; used by .load.
    def restore(data)
      @id = data[:id]
      @name = data[:name]
      @gene = data[:gene]
      @design = data[:design] || {}
      @constructs = data[:constructs] || []
      @experiments = data[:experiments] || []
      @audit = data[:audit] || []
      @created_at = Time.parse(data[:created_at])
    end

    # Notes in the trail that the file was read from an older schema.
    def record_upgrade(upgrade)
      record(:schema_upgraded, from: upgrade.from, to: upgrade.to, changes: upgrade.changes)
    end

    # Appends an entry to the append-only audit trail.
    def record(event, **details)
      @audit << { at: Time.now.utc.iso8601, event: event, **details }
    end

    # The experiment with +id+, or raises Error.
    def find_experiment(id)
      @experiments.find { |e| e[:id] == id } or raise Error, "unknown experiment #{id.inspect}"
    end
  end
end
