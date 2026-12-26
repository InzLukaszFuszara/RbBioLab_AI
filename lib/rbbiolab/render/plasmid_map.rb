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
    # Two views are drawn. The default is linearised, cut at the origin, as a
    # stack of tracks. #circular draws the construct as the ring a plasmid map
    # usually is, reading clockwise from twelve o'clock, which Render::Vulkan
    # rasterises arc by arc.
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

      # Colour of the backbone ring in the circular view.
      BACKBONE_COLOUR = [120, 130, 150, 255].freeze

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
      end

      # Adds the origin marker as the first track of the linear view.
      def origin
        @scene.track(:origin, lanes: [[0, MINIMUM_WIDTH, ORIGIN_COLOUR]])
        self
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
        origin.features.orfs(min_codons: min_codons).sites.gc
      end

      # Radius of the backbone ring, as a fraction of the smaller side.
      RING_RADIUS = 0.34

      # Thickness in pixels of the backbone circle.
      BACKBONE_THICKNESS = 4

      # Thickness in pixels of a ring of features or reading frames.
      RING_THICKNESS = 16

      # Thickness in pixels of a site or origin tick, which crosses the ring.
      TICK_THICKNESS = 26

      # How many bases a tick is widened to, so a restriction site is visible
      # on a whole-plasmid ring.
      TICK_BASES = 0.004

      # :call-seq:
      #   circular(min_codons: 50) -> self
      #
      # Draws the construct as a ring: the backbone, a ring of features, a ring
      # of reading frames, ticks for the sites of the unique cutters, and the
      # origin. The construct must be circular; a linear one is drawn as the
      # open arc it is, with a gap at the origin so the two ends are visible.
      def circular(min_codons: 50)
        radius = [scene.width, scene.height].min * RING_RADIUS
        scene.ring(:backbone, radius: radius, thickness: BACKBONE_THICKNESS,
                              arcs: backbone_arcs)
        scene.ring(:features, radius: radius, thickness: RING_THICKNESS, arcs: feature_arcs)
        scene.ring(:orfs, radius: radius + RING_THICKNESS, thickness: RING_THICKNESS,
                          arcs: orf_arcs(min_codons))
        scene.ring(:sites, radius: radius, thickness: TICK_THICKNESS, arcs: site_arcs)
        scene.ring(:origin, radius: radius, thickness: TICK_THICKNESS, arcs: [origin_arc])
        self
      end

      # Number of arcs drawn in the ring view.
      def arc_count = scene.arc_count

      private

      # The backbone: a full turn for a circular construct, and a turn with a
      # gap at the origin for a linear one.
      def backbone_arcs
        return [[0, construct.length, BACKBONE_COLOUR]] if construct.circular?

        [[tick_width, construct.length - tick_width, BACKBONE_COLOUR]]
      end

      # Arcs for the annotated features.
      def feature_arcs
        construct.features.map { |feature| arc(feature.start, feature.stop, FEATURE_COLOUR) }
      end

      # Arcs for the reading frames.
      def orf_arcs(min_codons)
        construct.orfs(min_codons: min_codons).map { |orf| arc(orf.start, orf.stop, ORF_COLOUR) }
      end

      # Ticks for the sites of the enzymes that cut exactly once.
      def site_arcs
        construct.sites(*construct.unique_cutters).map do |site|
          arc(site.position, site.position + site.enzyme.length, SITE_COLOUR)
        end
      end

      # The origin tick.
      def origin_arc = arc(0, 1, ORIGIN_COLOUR)

      # One arc, widened so a short feature is still a visible wedge.
      def arc(start, stop, colour) = [start, [stop, start + tick_width].max, colour]

      # How many bases an arc is widened to.
      def tick_width = [(construct.length * TICK_BASES).ceil, 1].max

      public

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
