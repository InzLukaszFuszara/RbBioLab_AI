# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require_relative "../errors"

module RbBioLab
  module Visual
    # Perceptual comparison of a capture against its baseline, with the
    # thresholds of VISUAL.md §5.
    #
    # The comparison runs on **RGBA buffers**, which is what the renderer hands
    # over before encoding, so no PNG decoder is needed. Comparing two PNG files
    # on disk needs the decoder that arrives with the GUI capture pipeline in
    # v0.2; until then Diff.compare is called from the render path.
    module Diff
      # Fraction of differing pixels above which a WARNING is raised.
      WARNING_THRESHOLD = 0.02

      # Fraction of differing pixels above which an ERROR is raised.
      ERROR_THRESHOLD = 0.10

      # Per-channel difference below which two pixels count as equal, which
      # absorbs dithering and font antialiasing.
      CHANNEL_TOLERANCE = 8

      module_function

      # :call-seq:
      #   Diff.compare(baseline, actual, width:, height:, critical_regions: []) -> hash
      #
      # Compares two RGBA buffers and returns
      # <tt>{ severity:, changed_fraction:, changed_pixels:, regions: }</tt>.
      # +critical_regions+ is an array of <tt>[x, y, w, h]</tt> rectangles: any
      # difference inside one of them is an ERROR, whatever the overall fraction.
      # Buffers of different sizes are an ERROR rather than an exception, because
      # a resized window is a finding and not a crash.
      def compare(baseline, actual, width:, height:, critical_regions: [])
        return mismatch_result(baseline, actual) if baseline.bytesize != actual.bytesize

        changed = changed_pixels(baseline, actual, width, height)
        fraction = changed.length.fdiv(width * height)
        hit_regions = critical_regions.select { |region| changed.any? { |p| inside?(p, region) } }

        {
          severity: severity_for(fraction, hit_regions),
          changed_fraction: fraction,
          changed_pixels: changed.length,
          regions: hit_regions
        }
      end

      # Coordinates of every pixel that differs by more than CHANNEL_TOLERANCE.
      def changed_pixels(baseline, actual, width, height)
        changed = []
        (width * height).times do |i|
          offset = i * 4
          4.times do |c|
            next if (baseline.getbyte(offset + c) - actual.getbyte(offset + c)).abs <= CHANNEL_TOLERANCE

            changed << [i % width, i / width]
            break
          end
        end
        changed
      end

      # The severity implied by a changed fraction and the critical regions hit.
      def severity_for(fraction, hit_regions)
        return :ERROR if !hit_regions.empty? || fraction > ERROR_THRESHOLD
        return :WARNING if fraction > WARNING_THRESHOLD

        :INFO
      end

      # True when a pixel lies inside an <tt>[x, y, w, h]</tt> rectangle.
      def inside?(pixel, region)
        x, y = pixel
        rx, ry, rw, rh = region
        x >= rx && x < rx + rw && y >= ry && y < ry + rh
      end

      # The result for buffers of different sizes.
      def mismatch_result(baseline, actual)
        {
          severity: :ERROR, changed_fraction: 1.0, changed_pixels: nil,
          regions: [],
          note: "buffer size changed: baseline #{baseline.bytesize} bytes, actual #{actual.bytesize} bytes"
        }
      end

      private_class_method :mismatch_result
    end
  end
end
