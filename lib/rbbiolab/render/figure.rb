# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require_relative "png"
require_relative "vulkan"

module RbBioLab
  module Render
    # A drawing surface for the views the genome browser needs that are not
    # tracks over a coordinate range: a heat map of cells, a contact matrix, an
    # arc diagram, a linear protein ladder and a mass spectrum.
    #
    #   figure = RbBioLab::Render::Figure.new(width: 640, height: 320)
    #   figure.cells([[Figure::WARM, nil], [nil, Figure::COOL]], origin: [10, 10], cell: 12)
    #   File.binwrite("map.png", figure.png)
    #
    # The primitives take pixels, not genome coordinates, because the modules in
    # RbBioLab::Browser decide the mapping and say in words what each axis is.
    # Colours are fixed constants so that a visual baseline means something: a
    # change in a frame is a change in the view, not in the renderer.
    #
    # Frames are drawn by the same deterministic CPU rasteriser the rest of the
    # render layer uses, so a headless visual run produces identical bytes on a
    # machine with no GPU. #device says so rather than claiming a GPU drew it.
    class Figure
      # Background colour of a figure, RGBA.
      BACKGROUND = Vulkan::BACKGROUND

      # A cell at the top of a scale: a methylated CpG, a close contact.
      WARM = [226, 112, 92, 255].freeze
      # A cell at the bottom of a scale: an unmethylated CpG, no contact.
      COOL = [52, 86, 128, 255].freeze
      # A cell whose read gave no call at that position.
      NO_CALL = [70, 74, 86, 255].freeze
      # A boundary, a baseline or an axis.
      RULE = [150, 158, 176, 255].freeze
      # An arc, a loop or a link between two positions.
      LINK = [196, 148, 226, 255].freeze
      # Something the view is drawing attention to: a variant, an annotated ion.
      HIGHLIGHT = [240, 196, 92, 255].freeze
      # A measurement with no annotation on it.
      PLAIN = [118, 158, 196, 255].freeze

      # [Integer] width of the figure in pixels.
      attr_reader :width
      # [Integer] height of the figure in pixels.
      attr_reader :height

      # :call-seq:
      #   Figure.new(width:, height:) -> figure
      #
      # An empty figure of this size, filled with the background colour.
      def initialize(width:, height:)
        @width = Integer(width)
        @height = Integer(height)
        @pixels = (BACKGROUND.pack("C4") * (@width * @height)).dup
      end

      # :call-seq:
      #   cells(grid, origin:, cell:, gap: 1) -> self
      #
      # Draws a grid of cells, row by row from +origin+. +grid+ is an array of
      # rows of RGBA quadruples; a +nil+ leaves the background showing, which is
      # how a position a read did not cover is drawn rather than as a value.
      def cells(grid, origin:, cell:, gap: 1)
        Array(grid).each_with_index do |row, r|
          Array(row).each_with_index do |rgba, c|
            next if rgba.nil?

            rectangle(origin[0] + (c * (cell + gap)), origin[1] + (r * (cell + gap)),
                      cell, cell, rgba)
          end
        end
        self
      end

      # :call-seq:
      #   rectangle(x, y, width, height, rgba) -> self
      #
      # Fills one rectangle, clipped to the figure.
      def rectangle(x, y, width, height, rgba)
        packed = rgba.pack("C4")
        x0 = Integer(x).clamp(0, @width)
        x1 = (Integer(x) + Integer(width)).clamp(0, @width)
        return self if x1 <= x0

        row = packed * (x1 - x0)
        (Integer(y)...(Integer(y) + Integer(height))).each do |line|
          next if line.negative? || line >= @height

          @pixels[((line * @width) + x0) * 4, (x1 - x0) * 4] = row
        end
        self
      end

      # :call-seq:
      #   bar(x, height, rgba, width: 2, baseline: nil) -> self
      #
      # Draws one vertical bar of +height+ pixels, growing upwards from
      # +baseline+, which defaults to the bottom of the figure. A spectrum and a
      # coverage profile are both drawn with this.
      def bar(x, height, rgba, width: 2, baseline: nil)
        foot = baseline || (@height - 1)
        rectangle(x, foot - Integer(height), width, Integer(height), rgba)
      end

      # :call-seq:
      #   link(from_x, to_x, rgba, baseline:, height: nil) -> self
      #
      # Draws one arc between two columns, as an arc diagram draws a loop: a
      # half ellipse above +baseline+, its height set by the distance between
      # the two ends unless one is given.
      def link(from_x, to_x, rgba, baseline:, height: nil)
        left, right = [Integer(from_x), Integer(to_x)].minmax
        half = (right - left) / 2.0
        return self if half < 1

        rise = height || [half, @height * 0.8].min
        (left..right).each do |x|
          offset = (x - (left + half)) / half
          y = baseline - (rise * Math.sqrt([1.0 - (offset * offset), 0.0].max))
          rectangle(x, y.round, 1, 2, rgba)
        end
        self
      end

      # :call-seq:
      #   rule(y, rgba: RULE, from: 0, to: nil, thickness: 1) -> self
      #
      # Draws a horizontal rule: an axis, a baseline, a track separator.
      def rule(y, rgba: RULE, from: 0, to: nil, thickness: 1)
        rectangle(from, y, (to || @width) - from, thickness, rgba)
      end

      # :call-seq:
      #   column(x, rgba: RULE, from: 0, to: nil, thickness: 1) -> self
      #
      # Draws a vertical rule: a domain boundary, a TAD boundary, a variant.
      def column(x, rgba: RULE, from: 0, to: nil, thickness: 1)
        rectangle(x, from, thickness, (to || @height) - from, rgba)
      end

      # :call-seq:
      #   shade(value, low: COOL, high: WARM) -> rgba
      #
      # The colour for a value in 0..1 on a two-colour scale, so a heat map and
      # a contact matrix share one scale. A value outside the range is clamped,
      # because a scale that silently extends is a scale nobody can read.
      def self.shade(value, low: COOL, high: WARM)
        fraction = Float(value).clamp(0.0, 1.0)
        low.each_with_index.map do |channel, index|
          index == 3 ? 255 : (channel + ((high[index] - channel) * fraction)).round
        end
      end

      # The RGBA buffer, row-major from the top.
      def frame = @pixels.dup

      # The figure as a PNG, ready for a visual-test capture.
      def png = Png.encode(@pixels, width: @width, height: @height)

      # :call-seq:
      #   device -> hash
      #
      # What drew this figure. The answer comes from the render layer's own
      # device report, so a user is never told a GPU drew a frame the CPU
      # rasteriser drew.
      def device = Vulkan.new.device
    end
  end
end
