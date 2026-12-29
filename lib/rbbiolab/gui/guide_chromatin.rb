# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require_relative "../epigenome/cell_type"
require_relative "../epigenome/track"

module RbBioLab
  module Gui
    # The chromatin part of the guide designer's window, added in v2.2.0.
    #
    # It lives beside DesignWindows rather than inside it because the designer's
    # module was already at the length limit, and because this is one subject:
    # which tracks the form named, how they are read, and what the window says
    # about the reading afterwards. The rule it carries is the one the whole
    # epigenome layer carries — a track is read for the biosample the user
    # chose, and without a biosample the designer refuses to rank for
    # chromatin at all.
    module GuideChromatin
      module_function

      # The chromatin data the form named, or nil when it named none. Each
      # track is read for the biosample the user chose, and the designer
      # refuses to rank for chromatin without one.
      def option(values)
        tracks = { accessibility: track(values, :accessibility, :atac),
                   nucleosome: track(values, :nucleosome, :nucleosome),
                   methylation: track(values, :methylation_track, :wgbs, graph: true),
                   marks: marks(values) }.reject { |_, value| value.nil? || value == [] }
        return nil if tracks.empty?

        tracks.merge(cell_type: values[:cell_type], chromosome: values[:chromosome] || "seq",
                     offset: (values[:sequence_start] || 1) - 1)
      end

      # One track the form named, read for the chosen biosample.
      def track(values, key, assay, graph: false)
        path = values[key]
        return nil if path.nil?

        cell_type = Epigenome::CellType.require!(values[:cell_type])
        reader = graph ? :read_bed_graph : :read_bed
        Epigenome::Track.public_send(reader, path, cell_type: cell_type, assay: assay,
                                                   source: File.basename(path), evidence: :replicated)
      end

      # The mark tracks the form named as NAME=PATH.
      def marks(values)
        Array(values[:tracks]).map do |entry|
          assay, path = entry.to_s.split("=", 2)
          raise Error, "the mark tracks are given as NAME=PATH" if path.nil?

          track({ cell_type: values[:cell_type], mark: path }, :mark, assay)
        end
      end

      # What the chromatin reading says: the cells it was read in, the flags
      # each candidate raised with the alternatives offered for it, and every
      # claim behind the readings, said once.
      #
      # The claims of every candidate are gathered, not only the first one's: a
      # methylated CpG or a nucleosome sits at one candidate's position and not
      # at the next one's, and showing the top row's claims alone would hide
      # exactly the candidate-specific findings this version exists to report.
      def notes(ranked)
        readings = ranked.filter_map { |entry| entry[:chromatin] }
        return [] if readings.empty?

        ["Chromatin read in #{readings.first.cell_type.label}."] +
          readings.select(&:flagged?).flat_map { |reading| flag_notes(reading) } +
          readings.flat_map { |reading| reading.claims.map(&:to_s) }.uniq
      end

      # One flagged candidate's reason and the alternatives offered for it.
      def flag_notes(reading)
        ["#{reading.guide.spacer}: #{reading.flags.join("; ")}"] +
          reading.advice.map { |line| "  try: #{line}" }
      end
    end
  end
end
