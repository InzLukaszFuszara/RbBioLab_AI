# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require_relative "../sequence"
require_relative "vulkan"

module RbBioLab
  module Render
    # Draws a construct as a map: one track for its features, one for its open
    # reading frames, one for the restriction sites a digest would use, and one
    # for GC content along the sequence.
    #
    #   map = RbBioLab::Render::PlasmidMap.new(plasmid)
    #   File.binwrite("map.png", map.features.sites(:EcoRI).gc.render)
    #
    # The map is drawn linearised, cut at the origin, because the rasteriser
    # behind Render::Vulkan draws horizontal spans. A circular ring view needs
    # the instanced GPU pipeline and arrives with it in v0.5.1; until then the
    # map says where the origin is rather than pretending to be a circle.
    class PlasmidMap
      # Colour, as RGBA, of an annotated feature.
      FEATURE_COLOUR = [90, 150, 220, 255].freeze

      # Colour of an open reading frame.
      ORF_COLOUR = [120, 200, 140, 255].freeze

      # Colour of a restriction site.
      SITE_COLOUR = [230, 130, 90, 255].freeze

      # Colour of a stretch whose GC content is above the construct's average.
      GC_COLOUR = [170, 170, 190, 255].freeze

      # Colour of the origin marker.
      ORIGIN_COLOUR = [240, 220, 120, 255].freeze

      # Window, in bases, that GC content is averaged over.
      GC_WINDOW = 100

      # Smallest width in bases a feature is drawn with, so a restriction site
      # stays visible on a whole-plasmid view.
      MINIMUM_WIDTH = 8

      # [Render::Vulkan::Scene] the scene being built.
      attr_reader :scene
      # [Cloning::Plasmid] the construct being drawn.
      attr_reader :construct

      # :call-seq:
      #   PlasmidMap.new(construct, width: 1280, height: 320) -> map
      #
      # A map of +construct+, with the origin marked.
      def initialize(construct, width: 1280, height: 320)
        @construct = construct
        @scene = Vulkan::Scene.new(width: width, height: height, view: 0...construct.length)
        @scene.track(:origin, lanes: [[0, MINIMUM_WIDTH, ORIGIN_COLOUR]])
      end

      # Adds the construct's annotated features.
      def features
        lanes = construct.features.map { |feature| lane(feature.start, feature.stop, FEATURE_COLOUR) }
        @scene.track(:features, lanes: lanes) unless lanes.empty?
        self
      end

      # Adds the open reading frames of at least +min_codons+ codons.
      def orfs(min_codons: 50)
        lanes = construct.orfs(min_codons: min_codons).map do |orf|
          lane(orf.start, orf.stop, ORF_COLOUR)
        end
        @scene.track(:orfs, lanes: lanes) unless lanes.empty?
        self
      end

      # Adds the sites of +enzymes+, or of every enzyme that cuts once when
      # none are named.
      def sites(*enzymes)
        found = enzymes.empty? ? construct.sites(*construct.unique_cutters) : construct.sites(*enzymes)
        lanes = found.map { |site| lane(site.position, site.position + site.enzyme.length, SITE_COLOUR) }
        @scene.track(:sites, lanes: lanes) unless lanes.empty?
        self
      end

      # Adds a GC content track: one lane per stretch whose GC content is
      # above the construct's average, neighbouring windows merged so the
      # track reads as regions rather than as a row per window.
      def gc
        text = construct.to_s
        average = Sequence.new(text).gc_content
        windows = (0...text.length).step(GC_WINDOW).select do |start|
          window = Sequence.new(text[start, GC_WINDOW].to_s)
          !window.empty? && window.gc_content > average
        end
        lanes = merge(windows).map { |from, to| [from, [to, text.length].min, GC_COLOUR] }
        @scene.track(:gc, lanes: lanes) unless lanes.empty?
        self
      end

      # Neighbouring windows joined into spans.
      def merge(starts)
        starts.each_with_object([]) do |start, spans|
          if spans.last && spans.last[1] == start
            spans.last[1] = start + GC_WINDOW
          else
            spans << [start, start + GC_WINDOW]
          end
        end
      end

      # Every track at once: features, frames, unique cutters and GC.
      def everything(min_codons: 50)
        features.orfs(min_codons: min_codons).sites.gc
      end

      # :call-seq:
      #   render(renderer = nil) -> string
      #
      # The map as PNG bytes.
      def render(renderer = nil)
        (renderer || Vulkan.new).frame_png(@scene)
      end

      # Number of lanes drawn so far, the origin lane included.
      def lane_count = @scene.lane_count

      private

      # One lane triple, widened so a short feature stays visible.
      def lane(start, stop, colour) = [start, [stop, start + MINIMUM_WIDTH].max, colour]
    end
  end
end
