# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require_relative "png"
require_relative "device"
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
    # From v0.3 the Vulkan device is enumerated and selected for real through
    # the installed loader (Render::Device), and #device reports which device
    # was chosen. The scene itself is still rasterised by the **CPU fallback**
    # in this file, so that headless visual tests produce identical frames on a
    # machine with no GPU and no display server; the instanced Vulkan pipeline
    # that replaces it — one draw call per track, one instance per lane — lands
    # in v0.8 with the structure viewer.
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

      # Name reported when no Vulkan device is selected.
      CPU_BACKEND_NAME = "software rasteriser (RbBioLab CPU fallback)"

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

        # [Array<Hash>] the rings added so far.
        def rings = (@rings ||= [])

        # :call-seq:
        #   ring(name, radius:, thickness:, arcs:) -> hash
        #
        # Adds a ring: a circular band of arcs, for a plasmid map. +arcs+ are
        # <tt>[start, stop, rgba]</tt> triples in scene coordinates, which are
        # wrapped onto the circle by #view, so the whole construct is one full
        # turn. The ring is drawn clockwise from twelve o'clock, as plasmid
        # maps are.
        def ring(name, radius:, thickness:, arcs:)
          entry = { name: name.to_sym, radius: Float(radius), thickness: Float(thickness),
                    arcs: arcs }
          rings << entry
          entry
        end

        # Total number of arcs across every ring.
        def arc_count = rings.sum { |entry| entry[:arcs].length }

        # [Array<Hash>] the atom groups added so far.
        def groups = (@groups ||= [])

        # :call-seq:
        #   atoms(name, spheres:, rotation: 0.0) -> hash
        #
        # Adds a group of atoms to draw as spheres. +spheres+ are
        # <tt>[x, y, z, radius, rgba]</tt> in ångströms, and +rotation+ turns
        # the group about the vertical axis, in radians, so a scenario can
        # orbit a structure frame by frame.
        #
        # The projection is orthographic and the spheres are flat discs shaded
        # by depth: this is a molecular view for reading a structure, not a ray
        # tracer, and #device[:drawn_by] says which it was.
        def atoms(name, spheres:, rotation: 0.0)
          entry = { name: name.to_sym, spheres: spheres, rotation: Float(rotation) }
          groups << entry
          entry
        end

        # Total number of atoms across every group.
        def atom_count = groups.sum { |entry| entry[:spheres].length }
      end

      # :call-seq:
      #   Vulkan.new(prefer_gpu: true) -> renderer
      #
      # +prefer_gpu+ false forces the CPU fallback, which is what
      # <tt>RBBIOLAB_VK_SOFTWARE=1</tt> sets for deterministic visual runs.
      def initialize(prefer_gpu: ENV["RBBIOLAB_VK_SOFTWARE"] != "1",
                     prefer_device: ENV.fetch("RBBIOLAB_VK_DEVICE", nil))
        @prefer_gpu = prefer_gpu
        @prefer_device = prefer_device
      end

      # :call-seq:
      #   device -> hash
      #
      # What a frame would be drawn on. From v0.3 the Vulkan device is selected
      # for real, through the installed loader (Render::Device), and reported
      # with its kind and API version; the frames themselves are still drawn by
      # the deterministic CPU rasteriser in this file, because the instanced GPU
      # pipeline lands in v0.8. The report says which of the two it is, so a user
      # is never told that a GPU drew a frame it did not draw.
      def device
        selected = vulkan_device
        return { backend: :cpu, name: CPU_BACKEND_NAME, drawn_by: :cpu_rasteriser } unless selected

        { backend: :vulkan, name: selected.name, kind: selected.kind, api: selected.api,
          hardware: selected.hardware?, drawn_by: :cpu_rasteriser }
      end

      # True when a Vulkan device was selected and wanted.
      def gpu? = !vulkan_device.nil?

      # :call-seq:
      #   vulkan_device -> Render::Device::Physical or nil
      #
      # The Vulkan device this renderer selected, or +nil+ when the loader, the
      # driver or the hardware is missing, or when the GPU was not wanted. The
      # answer is worked out once per renderer.
      def vulkan_device
        return @vulkan_device if defined?(@vulkan_device)

        @vulkan_device = @prefer_gpu ? Device.select(prefer: @prefer_device) : nil
      end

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
        scene.rings.each { |entry| draw_ring(pixels, scene, entry) }
        scene.groups.each { |entry| draw_atoms(pixels, scene, entry) }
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

      # Fills one ring into the RGBA buffer. Each pixel inside the band is
      # tested once: its angle round the centre gives a scene coordinate, and
      # the arc covering that coordinate gives the colour.
      def draw_ring(pixels, scene, entry)
        centre = [scene.width / 2.0, scene.height / 2.0]
        inner = entry[:radius] - (entry[:thickness] / 2)
        outer = entry[:radius] + (entry[:thickness] / 2)
        box = ring_box(scene, centre, outer)
        box.each do |x, y|
          distance = Math.hypot(x + 0.5 - centre[0], y + 0.5 - centre[1])
          next if distance < inner || distance > outer

          colour = arc_colour(scene, entry[:arcs], angle_coordinate(scene, centre, x, y))
          next if colour.nil?

          pixels[((y * scene.width) + x) * 4, 4] = colour.pack("C4")
        end
      end

      # Draws one group of atoms: rotate, project orthographically, then paint
      # the discs from the back forwards so a nearer atom covers a further one.
      def draw_atoms(pixels, scene, entry)
        projected = project(scene, entry)
        return if projected.empty?

        depths = projected.map { |sphere| sphere[:z] }
        range = [depths.max - depths.min, 1e-6].max
        projected.sort_by { |sphere| sphere[:z] }.each do |sphere|
          shade = 0.45 + (0.55 * ((sphere[:z] - depths.min) / range))
          draw_disc(pixels, scene, sphere, shade)
        end
      end

      # Every sphere of a group, rotated about the vertical axis and scaled so
      # that the whole group fits the frame with a margin.
      def project(scene, entry)
        spheres = entry[:spheres]
        return [] if spheres.empty?

        angle = entry[:rotation]
        turned = spheres.map do |x, y, z, radius, rgba|
          [(x * Math.cos(angle)) - (z * Math.sin(angle)), y,
           (x * Math.sin(angle)) + (z * Math.cos(angle)), radius, rgba]
        end
        scale, offset = projection_fit(scene, turned)
        turned.map do |x, y, z, radius, rgba|
          { x: (x * scale) + offset[0], y: offset[1] - (y * scale), z: z,
            radius: [radius * scale, 1.0].max, rgba: rgba || DEFAULT_LANE_COLOUR }
        end
      end

      # The scale and the frame centre that fit a group into the frame.
      def projection_fit(scene, spheres)
        xs = spheres.map(&:first)
        ys = spheres.map { |sphere| sphere[1] }
        extent = [[xs.max - xs.min, ys.max - ys.min].max, 1e-6].max
        scale = ([scene.width, scene.height].min * 0.86) / extent
        centre = [(xs.max + xs.min) / 2.0, (ys.max + ys.min) / 2.0]
        [scale, [(scene.width / 2.0) - (centre[0] * scale), (scene.height / 2.0) + (centre[1] * scale)]]
      end

      # One flat disc, shaded by depth.
      def draw_disc(pixels, scene, sphere, shade)
        packed = shaded(sphere[:rgba], shade).pack("C4")
        disc_rows(scene, sphere).each do |y|
          disc_columns(scene, sphere, y).each do |x|
            pixels[((y * scene.width) + x) * 4, 4] = packed
          end
        end
      end

      # A colour darkened by its depth, with the alpha left alone.
      def shaded(rgba, shade)
        rgba.each_with_index.map { |value, index| index == 3 ? value : (value * shade).round }
      end

      # The rows of the frame a disc touches.
      def disc_rows(scene, sphere)
        low = (sphere[:y] - sphere[:radius]).floor.clamp(0, scene.height - 1)
        high = (sphere[:y] + sphere[:radius]).ceil.clamp(0, scene.height - 1)
        (low..high)
      end

      # The columns of one row that fall inside the disc.
      def disc_columns(scene, sphere, row)
        offset = (row + 0.5 - sphere[:y])**2
        half = Math.sqrt([(sphere[:radius]**2) - offset, 0.0].max)
        low = (sphere[:x] - half).ceil.clamp(0, scene.width - 1)
        high = (sphere[:x] + half).floor.clamp(0, scene.width - 1)
        low > high ? [] : (low..high)
      end

      # The pixels that could fall inside a ring of this radius.
      def ring_box(scene, centre, outer)
        xs = ([(centre[0] - outer).floor, 0].max..[(centre[0] + outer).ceil, scene.width - 1].min)
        ys = ([(centre[1] - outer).floor, 0].max..[(centre[1] + outer).ceil, scene.height - 1].min)
        ys.to_a.product(xs.to_a).map { |y, x| [x, y] }
      end

      # The scene coordinate a pixel's angle stands for, measured clockwise
      # from twelve o'clock, as a plasmid map is read.
      def angle_coordinate(scene, centre, x, y)
        angle = Math.atan2(x + 0.5 - centre[0], centre[1] - (y + 0.5))
        angle += 2 * Math::PI if angle.negative?
        view = scene.view || (0...1)
        span = [view.last - view.first, 1].max.to_f
        view.first + ((angle / (2 * Math::PI)) * span)
      end

      # The colour of the arc covering +coordinate+, or +nil+ where none does.
      def arc_colour(_scene, arcs, coordinate)
        arc = arcs.find { |start, stop, _| coordinate >= start && coordinate < stop }
        arc&.last || nil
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
