# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require "digest"
require_relative "../errors"
require_relative "../version"
require_relative "../analysis"

module RbBioLab
  module Analysis
    # What a run has to record to be repeatable, checked rather than described.
    #
    # The v0.9 rules — images pinned by digest, nothing executed, the run in the
    # audit trail — extended to the programs this version adds. Two things are
    # new and are the ones most often missing: the search database, which
    # changes between runs and decides what can be identified at all, and the
    # basecalling model, which decides what a modification call is.
    module Provenance
      # What a repeatable run records.
      REQUIRED = {
        images: "every container pinned by digest, never by tag",
        tool_versions: "the version of each program, as the program reports it",
        database: "the search database's path and SHA-256, where a search was run",
        parameters: "the parameter file itself, not a description of it",
        reference: "the genome build or proteome release, by name and version",
        command: "the command line as it was run"
      }.freeze

      # What this version adds to the v0.9 list, and why.
      ADDED_HERE = {
        database: "a proteomics result cannot be repeated without the database it was " \
                  "searched against: the same spectra against a different database give a " \
                  "different answer, and the database is the part that changes most often",
        basecaller: "a long-read modification call is a property of the basecalling model " \
                    "as much as of the DNA, so the model and its version belong with the data"
      }.freeze

      # Said on every record.
      A_TAG_MOVES =
        "An image named by tag is not pinned. The tag can be moved to another image after the " \
        "run, and then the record describes a run that cannot be repeated — which is the one " \
        "thing the record exists to prevent."

      module_function

      # :call-seq:
      #   Provenance.check(record) -> Hash
      #
      # What a run's record holds and what it is missing. +record+ is a hash
      # with any of the keys of +REQUIRED+.
      def check(record)
        given = record.transform_keys { |key| key.to_s.to_sym }
        missing = REQUIRED.keys.reject { |key| present?(given[key]) }
        unpinned = unpinned_images(given[:images])
        { complete: missing.empty? && unpinned.empty?,
          recorded: REQUIRED.keys.select { |key| present?(given[key]) },
          missing: missing.to_h { |key| [key, REQUIRED[key]] },
          unpinned: unpinned,
          written_by: "RbBioLab AI #{RbBioLab::VERSION}",
          notes: notes_for(missing, unpinned, given) }
      end

      # :call-seq:
      #   Provenance.digest(path) -> string
      #
      # The SHA-256 of a file the record has to be able to name again.
      def digest(path)
        raise ValidationError, "#{path} is not a file this record can name" unless
          File.file?(path)

        Digest::SHA256.file(path).hexdigest
      end

      # Whether a value was given at all.
      def present?(value)
        return false if value.nil?
        return !value.empty? if value.respond_to?(:empty?)

        true
      end

      # The images that are named by tag rather than pinned by digest.
      def unpinned_images(images)
        return [] if images.nil?

        Array(images).to_h { |entry| entry.is_a?(Array) ? entry : [entry, entry] }
                     .reject { |_, image| image.to_s.include?("@sha256:") }
                     .keys
      end

      # What the record's reader has to be told.
      def notes_for(missing, unpinned, given)
        notes = []
        notes << A_TAG_MOVES unless unpinned.empty?
        unpinned.each do |tool|
          notes << "#{tool} is named by tag. Pin it as image@sha256:… before the run, not " \
                   "after it: afterwards the digest you record may not be the one that ran."
        end
        ADDED_HERE.each do |key, reason|
          notes << "#{key}: #{reason}" if missing.include?(key) || !present?(given[key])
        end
        notes << "This record describes a run that this application did not carry out. It " \
                 "writes the workflow and the record; the run is somebody else's."
        notes
      end

      private_class_method :present?, :unpinned_images, :notes_for
    end
  end
end
