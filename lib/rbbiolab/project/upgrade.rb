# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require_relative "../errors"
require_relative "../version"

module RbBioLab
  class Project
    # The upgrade path for a project file written by an older version.
    #
    #   data = JSON.parse(File.read(path), symbolize_names: true)
    #   result = RbBioLab::Project::Upgrade.apply(data)
    #   result.changes   # what the upgrade did, in order
    #
    # A project file outlives the version that wrote it. Someone opens a file
    # from a year ago and the application has to either read it or say why it
    # cannot — refusing to open last year's work, with no further explanation,
    # is the behaviour this module exists to prevent.
    #
    # Two directions, two different answers. An older file is migrated step by
    # step, each step recorded, and the upgrade is appended to the project's
    # own audit trail, because a file that changed shape should say so. A file
    # from a *newer* version is refused outright: this version does not know
    # what that one added, and guessing would quietly drop it.
    module Upgrade
      # The schema version this release writes.
      CURRENT = 2

      # The oldest version this release can still read.
      OLDEST = 1

      # What changed at each version, for the reader of an upgraded file.
      HISTORY = {
        1 => "the first project format: identity, design, constructs, experiments " \
             "and the audit trail",
        2 => "records the application version that wrote the file, and stores the " \
             "design's keys consistently, so a project read back from disk behaves " \
             "like one held in memory"
      }.freeze

      # The result of reading a file's version.
      Result = Struct.new(:data, :from, :to, :changes, :upgraded, :notes, keyword_init: true) do
        # True when anything had to be migrated.
        def upgraded? = upgraded
      end

      module_function

      # :call-seq:
      #   Upgrade.apply(data) -> result
      #
      # Migrates parsed project data to the current schema. Raises FormatError
      # for a version this release cannot read, in either direction.
      def apply(data)
        from = version_of(data)
        check!(from)
        changes = []
        migrated = ((from + 1)..CURRENT).reduce(data) do |carried, step|
          changes << "#{step - 1} to #{step}: #{HISTORY.fetch(step)}"
          send(:"to_v#{step}", carried)
        end
        Result.new(data: migrated, from: from, to: CURRENT, changes: changes,
                   upgraded: from != CURRENT, notes: notes_for(from)).freeze
      end

      # :call-seq:
      #   Upgrade.version_of(data) -> integer
      #
      # The schema version of parsed project data. A file with no version at
      # all is read as version 1, which is the version that did not write one
      # reliably, and only when it has the shape of a project.
      def version_of(data)
        version = data[:schema_version] || data["schema_version"]
        return Integer(version) unless version.nil?
        unless project_shaped?(data)
          raise FormatError, "this file has no schema version and does not look like " \
                             "a project"
        end

        1
      end

      # :call-seq:
      #   Upgrade.readable?(version) -> boolean
      #
      # True for a version this release can open.
      def readable?(version) = version.between?(OLDEST, CURRENT)

      # Raises FormatError unless this release can read the version.
      def check!(from)
        return if readable?(from)

        raise FormatError, refusal_for(from)
      end

      # Why a version cannot be read, in words that say what to do about it.
      def refusal_for(from)
        if from > CURRENT
          "this project file is schema version #{from}, written by a later version of " \
            "RbBioLab AI than #{RbBioLab::VERSION}. Upgrade the application rather than " \
            "opening it here: this version does not know what that one stores, and " \
            "saving it back would drop it."
        else
          "project schema version #{from} is older than any version this release can " \
            "read (#{OLDEST}); open it with a release from that era and save it forward."
        end
      end

      # Version 1 to 2: record who wrote the file, and make the design's keys
      # survive the round trip through JSON.
      def to_v2(data)
        data.merge(schema_version: 2, written_by: RbBioLab::VERSION,
                   design: symbolise(data[:design] || data["design"] || {}))
      end

      # A hash whose keys are symbols, however it came back from JSON.
      def symbolise(design)
        design.to_h { |key, value| [key.to_sym, value] }
      end

      # True when a versionless file still looks like a project.
      def project_shaped?(data)
        %i[id name].all? { |key| data.key?(key) || data.key?(key.to_s) }
      end

      # What the reader of an upgraded file should be told.
      def notes_for(from)
        return ["The file was already at the current schema version."] if from == CURRENT

        ["The file was written by an older version and has been upgraded in memory.",
         "Nothing on disk changed until the project is saved.",
         "The upgrade is appended to the project's audit trail, so the record says " \
         "that the shape changed."]
      end
    end
  end
end
