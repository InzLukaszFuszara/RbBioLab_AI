# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require_relative "view"
require_relative "../render/figure"

module RbBioLab
  module Browser
    # The multi-track browser: accessibility, histone marks, per-CpG
    # methylation, ChromHMM states and cCREs over one coordinate range, with
    # guide candidates and predicted dCas9 binding sites drawn over them.
    #
    #   view = RbBioLab::Browser::Tracks.view(
    #     cell_type: "HSPC", locus: 5_225_000...5_230_000,
    #     layers: [{ kind: :accessibility, biosample: "HSPC", features: [[5_226_000, 5_226_400, 0.8]] }]
    #   )
    #
    # The cell type is the axis, not a filter: a track belongs to the biosample
    # it was measured in, and this view will not place two biosamples on one
    # frame. Averaging them would produce a picture of neither.
    module Tracks
      # The track kinds the browser draws, in the order they are stacked.
      KINDS = %i[accessibility marks methylation states elements guides binding].freeze

      # What each kind is, and what it is not.
      MEANS = {
        accessibility: "open chromatin in this biosample, as the assay called it",
        marks: "a histone mark's signal, which is an average over the cells in the sample",
        methylation: "per-CpG methylation, each point a position rather than a region",
        states: "a ChromHMM state, which is a model's label and not a measurement",
        elements: "a catalogued candidate element: a cCRE is a candidate, named so",
        guides: "a guide candidate drawn over the tracks it would be cut in",
        binding: "a predicted dCas9 binding site, which carries no specificity score"
      }.freeze

      # Said on every frame, because a browser makes agreement look like proof.
      TRACKS_ARE_NOT_ALIGNED_IN_TIME =
        "The tracks were measured in separate experiments. Two signals lining up " \
        "in the view is an alignment of coordinates, not of cells or of time."

      # Said whenever more than one biosample is offered.
      ONE_BIOSAMPLE_PER_FRAME =
        "A frame shows one biosample. Tracks from two biosamples are not averaged " \
        "into one picture, because the average is a picture of neither."

      # Said where a guide or a binding site is drawn.
      A_SITE_IS_NOT_AN_OUTCOME =
        "A guide or a binding site drawn over a track is a position. Whether " \
        "anything happened there is a measurement, and this view holds none."

      module_function

      # :call-seq:
      #   view(cell_type:, locus:, layers:, width: 1280) -> Browser::View
      #
      # Builds the browser view. +layers+ is an array of hashes with +:kind+,
      # +:biosample+ and +:features+, each feature <tt>[start, stop, value]</tt>
      # with the value in 0..1 where the kind has one.
      #
      # Raises ArgumentError where the cell type is missing, because a track
      # without the cells it was measured in cannot be read, and where two
      # biosamples are given at once.
      def view(cell_type:, locus:, layers:, width: 1280)
        name = cell_type.to_s.strip
        raise ArgumentError, "a track belongs to a biosample: name the cell type" if name.empty?

        drawn = Array(layers).map { |layer| normalise(layer, name) }
        others = drawn.map { |layer| layer[:biosample] }.uniq - [name]
        raise ArgumentError, "#{ONE_BIOSAMPLE_PER_FRAME} Given: #{others.join(", ")}" if others.any?

        View.new(title: title(drawn, name, locus), columns: %w[TRACK SOURCE FEATURES MEANS],
                 rows: rows(drawn), notes: notes(drawn),
                 figure: frame(drawn, locus, width))
      end

      # :call-seq:
      #   stack(layers) -> Array<Symbol>
      #
      # The kinds in the order they are drawn, with the ones nobody supplied
      # left out rather than drawn empty.
      def stack(layers)
        given = Array(layers).map { |layer| layer[:kind].to_sym }
        KINDS.select { |kind| given.include?(kind) }
      end

      # One layer with its defaults filled in.
      def normalise(layer, cell_type)
        kind = layer[:kind].to_sym
        raise ArgumentError, "unknown track kind #{kind}" unless KINDS.include?(kind)

        { kind: kind, biosample: (layer[:biosample] || cell_type).to_s,
          features: Array(layer[:features]) }
      end

      # The heading, which names the biosample rather than leaving it to a key.
      def title(drawn, cell_type, locus)
        span = locus.is_a?(Range) ? "#{locus.first}-#{locus.last}" : locus.to_s
        "#{drawn.length} track(s) over #{span} in #{cell_type}"
      end

      # One row per track: what it is, where it came from, how much of it is in
      # view, and what it means.
      def rows(drawn)
        stack(drawn).map do |kind|
          layer = drawn.find { |entry| entry[:kind] == kind }
          [kind.to_s, layer[:biosample], layer[:features].length.to_s, MEANS[kind]]
        end
      end

      # The sentences that travel with the frame.
      def notes(drawn)
        kinds = stack(drawn)
        sentences = [TRACKS_ARE_NOT_ALIGNED_IN_TIME, ONE_BIOSAMPLE_PER_FRAME]
        sentences << A_SITE_IS_NOT_AN_OUTCOME if kinds.intersect?(%i[guides binding])
        if kinds.include?(:states)
          sentences << "A ChromHMM state is a label a model gave a combination of marks. " \
                       "The marks are the measurement; the state is an interpretation of them."
        end
        sentences
      end

      # The frame: one band per track, each feature shaded by its value.
      def frame(drawn, locus, width)
        kinds = stack(drawn)
        band = 34
        figure = Render::Figure.new(width: width, height: [kinds.length * band, band].max)
        kinds.each_with_index do |kind, index|
          layer = drawn.find { |entry| entry[:kind] == kind }
          top = index * band
          figure.rule(top, from: 0, to: width)
          layer[:features].each do |feature|
            draw(figure, feature, locus: locus, width: width, top: top, kind: kind)
          end
        end
        figure
      end

      # One feature, placed by coordinate and shaded by value.
      def draw(figure, feature, locus:, width:, top:, kind:)
        start, stop, value = feature
        first = locus.is_a?(Range) ? locus.first : 0
        last = locus.is_a?(Range) ? locus.last : width
        span = [last - first, 1].max.to_f
        x0 = (((start - first) / span) * width).floor
        x1 = [(((stop - first) / span) * width).ceil, x0 + 2].max
        figure.rectangle(x0, top + 6, x1 - x0, 22, colour(kind, value))
      end

      # The colour of a feature: the shared scale where the kind has a value,
      # the highlight where it is a position the user put there.
      def colour(kind, value)
        return Render::Figure::HIGHLIGHT if %i[guides binding].include?(kind)
        return Render::Figure::PLAIN if value.nil?

        Render::Figure.shade(value)
      end

      private_class_method :normalise, :title, :rows, :notes, :frame, :draw, :colour
    end
  end
end
