# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require_relative "vulkan"

module RbBioLab
  module Render
    # Builds the genome browser scene: annotation, guide and variant tracks over
    # one coordinate range.
    #
    #   tracks = RbBioLab::Render::GenomeTracks.new(view: 5_225_000...5_230_000)
    #   tracks.annotations(gff3.genes)
    #   tracks.guides(assessed)
    #   tracks.variants(vcf.in_range("11", 5_225_000, 5_230_000))
    #   File.binwrite("locus.png", tracks.render)
    #
    # The scene is data, not pixels, so the same tracks can be drawn by the CPU
    # rasteriser for a headless visual test and, from the GPU pipeline, by
    # Vulkan. Colours are fixed here so that a visual baseline means something:
    # a colour change is a change in the design, not in the renderer.
    class GenomeTracks
      # Colour of a gene body, RGBA.
      GENE_COLOUR = [120, 130, 150, 255].freeze
      # Colour of an exon.
      EXON_COLOUR = [170, 185, 210, 255].freeze
      # Colour of a coding part.
      CDS_COLOUR = [210, 220, 240, 255].freeze
      # Colour of a regulatory element.
      REGULATORY_COLOUR = [150, 120, 200, 255].freeze
      # Colour of a guide that the patient's variants leave intact.
      GUIDE_VALID_COLOUR = [60, 170, 120, 255].freeze
      # Colour of a guide a variant alters without invalidating.
      GUIDE_ALTERED_COLOUR = [230, 180, 60, 255].freeze
      # Colour of a guide a variant invalidates.
      GUIDE_INVALID_COLOUR = [220, 80, 80, 255].freeze
      # Colour of a guide assessed against no variants.
      GUIDE_PLAIN_COLOUR = [60, 160, 230, 255].freeze
      # Colour of a patient variant.
      VARIANT_COLOUR = [240, 120, 180, 255].freeze

      # Smallest width in bases a feature is drawn with, so a single-base
      # variant is still visible at locus scale.
      MINIMUM_FEATURE_WIDTH = 1

      # [Render::Vulkan::Scene] the scene being built.
      attr_reader :scene

      # :call-seq:
      #   GenomeTracks.new(view:, width: 1280, height: 400) -> tracks
      #
      # +view+ is the 0-based half-open coordinate range the browser shows.
      def initialize(view:, width: 1280, height: 400)
        @scene = Vulkan::Scene.new(width: width, height: height, view: view)
      end

      # :call-seq:
      #   annotations(genes, regulatory: []) -> self
      #
      # Adds a track per gene: the gene body, then its canonical transcript's
      # exons and coding parts, and a track of regulatory elements.
      def annotations(genes, regulatory: [])
        lanes = []
        Array(genes).each do |gene|
          lanes << lane(gene.start, gene.stop, GENE_COLOUR)
          transcript = gene.respond_to?(:canonical_transcript) ? gene.canonical_transcript : nil
          next if transcript.nil?

          transcript.exons.each { |exon| lanes << lane(exon.start, exon.stop, EXON_COLOUR) }
          transcript.cds.each { |cds| lanes << lane(cds.start, cds.stop, CDS_COLOUR) }
        end
        Array(regulatory).each { |feature| lanes << lane(feature.start, feature.stop, REGULATORY_COLOUR) }

        @scene.track(:annotations, lanes: lanes) unless lanes.empty?
        self
      end

      # :call-seq:
      #   guides(candidates) -> self
      #
      # Adds a guide track. Candidates may be Guide values, the ranked hashes
      # RbBioLab.design_guides returns, or GuideAssessment values; an assessment
      # colours its lane by status, so an invalidated candidate is visible as
      # such in the browser.
      def guides(candidates)
        lanes = Array(candidates).map do |candidate|
          guide = guide_of(candidate)
          lane(guide.start, guide.stop, guide_colour(candidate))
        end
        @scene.track(:guides, lanes: lanes) unless lanes.empty?
        self
      end

      # :call-seq:
      #   variants(records) -> self
      #
      # Adds a track of the patient's variants.
      def variants(records)
        lanes = Array(records).map { |variant| lane(variant.position, variant.stop, VARIANT_COLOUR) }
        @scene.track(:variants, lanes: lanes) unless lanes.empty?
        self
      end

      # :call-seq:
      #   render(renderer = nil) -> string
      #
      # The scene as PNG bytes, ready for a visual capture or for the GUI.
      def render(renderer = nil)
        (renderer || Vulkan.new).frame_png(@scene)
      end

      # Number of lanes in the scene.
      def lane_count = @scene.lane_count

      private

      # One lane triple, widened so a single base stays visible.
      def lane(start, stop, colour)
        [start, [stop, start + MINIMUM_FEATURE_WIDTH].max, colour]
      end

      # The Guide inside whatever the caller passed.
      def guide_of(candidate)
        return candidate.guide if candidate.respond_to?(:guide)
        return candidate[:guide] if candidate.is_a?(Hash)

        candidate
      end

      # The colour a candidate's lane gets.
      def guide_colour(candidate)
        return GUIDE_PLAIN_COLOUR unless candidate.respond_to?(:status)

        case candidate.status
        when :invalidated then GUIDE_INVALID_COLOUR
        when :altered then GUIDE_ALTERED_COLOUR
        else GUIDE_VALID_COLOUR
        end
      end
    end
  end
end
