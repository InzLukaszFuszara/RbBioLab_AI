# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require_relative "png"
require_relative "../native"

module RbBioLab
  module Render
    # The Vulkan render layer.
    #
    # Genome tracks, off-target lanes and, from v0.8, molecular structures are
    # drawn by the Rust renderer through Vulkan. The Ruby side owns the scene —
    # a list of tracks and the lanes inside them — and asks the renderer for a
    # frame; the renderer returns an RGBA buffer, which Png.encode turns into the
    # artefact a visual test needs.
    #
    # In v0.1 the Rust side enumerates Vulkan devices and the scene is
    # rasterised by the **CPU fallback** in this file, so that headless visual
    # tests run on machines with no GPU and no display server. The Vulkan
    # pipeline that replaces the fallback is instanced — one draw call per track,
    # one instance per lane — and lands with the genome browser in v0.2.
    #
    #   scene = RbBioLab::Render::Vulkan::Scene.new(width: 640, height: 200)
    #   scene.track(:guides, lanes: guides.map { |g| [g.start, g.stop, [60, 160, 230, 255]] })
    #   File.binwrite("frame.png", RbBioLab::Render::Vulkan.new.frame_png(scene))
    #
    class Vulkan
      # Background colour of a frame, RGBA.
      BACKGROUND = [18, 20, 26, 255].freeze

      # Colour used for a lane that was given none, RGBA.
      DEFAULT_LANE_COLOUR = [90, 170, 240, 255].freeze

      # Height in pixels of one track lane.
      LANE_HEIGHT = 14

      # Vertical gap between tracks.
      TRACK_GAP = 6

      # A scene: tracks of coloured lanes over a shared coordinate range.
      class Scene
        # [Integer] frame width in pixels.
        attr_reader :width
        # [Integer] frame height in pixels.
        attr_reader :height
        # [Array<Hash>] the tracks added so far.
        attr_reader :tracks
        # [Range] the coordinate range mapped onto the frame width.
        attr_accessor :view

        # :call-seq:
        #   Scene.new(width:, height:, view: 0..1) -> scene
        #
        # An empty scene. +view+ is the half-open coordinate range the frame
        # shows; #track sets it from the data when it is left at its default.
        def initialize(width:, height:, view: nil)
          @width = Integer(width)
          @height = Integer(height)
          @tracks = []
          @view = view
        end

        # :call-seq:
        #   track(name, lanes:) -> hash
        #
        # Adds a track. +lanes+ is an array of <tt>[start, stop, rgba]</tt>
        # triples in scene coordinates. The view grows to contain every lane
        # unless it was given explicitly.
        def track(name, lanes:)
          entry = { name: name.to_sym, lanes: lanes }
          @tracks << entry
          unless lanes.empty?
            low = lanes.map(&:first).min
            high = lanes.map { |l| l[1] }.max
            @view = @view.nil? ? (low...high) : ([@view.first, low].min...[@view.last, high].max)
          end
          entry
        end

        # Total number of lanes across every track.
        def lane_count = @tracks.sum { |t| t[:lanes].length }
      end

      # :call-seq:
      #   Vulkan.new(prefer_gpu: true) -> renderer
      #
      # +prefer_gpu+ false forces the CPU fallback, which is what
      # <tt>RBBIOLAB_VK_SOFTWARE=1</tt> sets for deterministic visual runs.
      def initialize(prefer_gpu: ENV["RBBIOLAB_VK_SOFTWARE"] != "1")
        @prefer_gpu = prefer_gpu
      end

      # :call-seq:
      #   device -> hash
      #
      # The device a frame would be drawn on: the Vulkan device reported by the
      # native layer, or the CPU fallback.
      def device
        return { backend: :cpu, name: "software rasteriser (RbBioLab CPU fallback)" } unless gpu?

        { backend: :vulkan, name: Native.capabilities[:version] }
      end

      # True when a Vulkan device is available and wanted.
      def gpu? = @prefer_gpu && vulkan_device_available?

      # Whether the native layer reports a usable Vulkan device. Device
      # selection through +ash+ lands with the genome browser in v0.2; until
      # then every frame is rasterised by the CPU fallback.
      def vulkan_device_available? = false

      # :call-seq:
      #   frame(scene) -> string
      #
      # Renders +scene+ and returns the RGBA buffer, row-major from the top.
      def frame(scene)
        pixels = (BACKGROUND.pack("C4") * (scene.width * scene.height)).dup
        y = TRACK_GAP
        scene.tracks.each do |track|
          track[:lanes].each do |lane|
            draw_lane(pixels, scene, y, lane)
            y += LANE_HEIGHT
          end
          y += TRACK_GAP
        end
        pixels
      end

      # :call-seq:
      #   frame_png(scene) -> string
      #
      # Renders +scene+ and encodes it as PNG, ready for a visual-test capture.
      def frame_png(scene)
        Png.encode(frame(scene), width: scene.width, height: scene.height)
      end

      private

      # Fills one lane rectangle into the RGBA buffer. +lane+ is the
      # <tt>[start, stop, rgba]</tt> triple the scene was given.
      def draw_lane(pixels, scene, top, lane)
        start, stop, rgba = lane
        x0, x1 = horizontal_span(scene, start, stop)
        colour = (rgba || DEFAULT_LANE_COLOUR).pack("C4") * (x1 - x0)

        (top...[top + LANE_HEIGHT - 2, scene.height].min).each do |y|
          next if y.negative?

          pixels[((y * scene.width) + x0) * 4, (x1 - x0) * 4] = colour
        end
      end

      # The pixel columns <tt>[x0, x1)</tt> that a coordinate range maps to.
      def horizontal_span(scene, start, stop)
        view = scene.view || (0...1)
        span = [view.last - view.first, 1].max.to_f
        x0 = (((start - view.first) / span) * scene.width).floor.clamp(0, scene.width - 1)
        x1 = (((stop - view.first) / span) * scene.width).ceil.clamp(x0 + 1, scene.width)
        [x0, x1]
      end
    end
  end
end
