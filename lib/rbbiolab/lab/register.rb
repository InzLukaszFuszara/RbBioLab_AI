# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require "digest"
require_relative "../errors"
require_relative "../lab"

module RbBioLab
  module Lab
    # The experiment register: what the project's graph says, and where it
    # does not hold together.
    #
    #   RbBioLab::Lab::Register.gaps(project)
    #   # => [{ kind: :experiment_open, ... }, { kind: :data_unchecksummed, ... }]
    #   RbBioLab::Lab::Register.verify_data(project, root: "runs/")
    #
    # A notebook is useful when it is complete, so the register's job is to
    # name what is incomplete: an experiment with no conclusion, a construct
    # nothing was ever done with, a data file with no checksum, a protocol
    # digest that no version on hand matches. None of it is an error — an open
    # experiment is simply an experiment still running — and none of it is
    # hidden either.
    module Register
      # What a gap can be, and the sentence that explains it.
      GAPS = {
        experiment_open: "has no conclusion recorded",
        experiment_without_data: "has no raw data attached",
        construct_unused: "has no experiment against it",
        data_unchecksummed: "was attached without a checksum, so a later change cannot be seen",
        protocol_unknown: "names a protocol digest that is not among the versions given"
      }.freeze

      module_function

      # :call-seq:
      #   Register.summary(project) -> hash
      #
      # The counts a dashboard shows: constructs, experiments, data files,
      # conclusions and open experiments.
      def summary(project)
        experiments = project.experiments
        { constructs: project.constructs.length, experiments: experiments.length,
          data_files: experiments.sum { |experiment| experiment[:data].length },
          conclusions: experiments.count { |experiment| experiment[:conclusion] },
          open: experiments.count { |experiment| experiment[:conclusion].nil? },
          audit_entries: project.audit.length }
      end

      # :call-seq:
      #   Register.gaps(project, protocols: []) -> array
      #
      # Everything in the graph that is incomplete, each with its kind, the
      # thing it is about and a sentence for a report.
      def gaps(project, protocols: [])
        digests = protocols.map(&:digest)
        project.experiments.flat_map { |experiment| experiment_gaps(experiment, digests) } +
          unused_constructs(project)
      end

      # :call-seq:
      #   Register.verify_data(project, root: ".") -> array
      #
      # Re-reads every data file that carries a SHA-256 checksum and reports
      # whether it still matches. A missing file is reported as missing, not
      # as a mismatch.
      def verify_data(project, root: ".")
        project.experiments.flat_map do |experiment|
          experiment[:data].map { |entry| verify_entry(experiment, entry, root) }
        end
      end

      # :call-seq:
      #   Register.checksum(path) -> string
      #
      # The SHA-256 of a file, in the form the register stores.
      def checksum(path) = "sha256:#{Digest::SHA256.file(path).hexdigest}"

      # One experiment's gaps.
      def experiment_gaps(experiment, digests)
        gaps = []
        gaps << gap(:experiment_open, experiment[:title], experiment[:id]) if
          experiment[:conclusion].nil?
        gaps << gap(:experiment_without_data, experiment[:title], experiment[:id]) if
          experiment[:data].empty?
        experiment[:data].each do |entry|
          gaps << gap(:data_unchecksummed, entry[:path], experiment[:id]) if entry[:checksum].nil?
        end
        protocol = experiment[:protocol]
        gaps << gap(:protocol_unknown, protocol.to_s[0, 12], experiment[:id]) if
          protocol && !digests.empty? && !digests.include?(protocol)
        gaps
      end

      # Constructs no experiment refers to.
      def unused_constructs(project)
        used = project.experiments.map { |experiment| experiment[:construct_id] }
        project.constructs.reject { |construct| used.include?(construct[:id]) }
               .map { |construct| gap(:construct_unused, construct[:name], construct[:id]) }
      end

      # One data entry re-read from disk.
      def verify_entry(experiment, entry, root)
        path = File.expand_path(entry[:path], root)
        recorded = entry[:checksum]
        return { path: entry[:path], status: :no_checksum, experiment_id: experiment[:id] } if
          recorded.nil?
        return { path: entry[:path], status: :missing, experiment_id: experiment[:id] } unless
          File.file?(path)

        actual = checksum(path)
        status = actual == recorded ? :matches : :changed
        { path: entry[:path], status: status, recorded: recorded, actual: actual,
          experiment_id: experiment[:id] }
      end

      # One gap, with the sentence a report prints.
      def gap(kind, subject, id)
        { kind: kind, subject: subject, id: id, text: "#{subject} #{GAPS.fetch(kind)}." }
      end
    end
  end
end
