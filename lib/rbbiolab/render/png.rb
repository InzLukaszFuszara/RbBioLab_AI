# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require "zlib"

module RbBioLab
  # Rendering: the Vulkan layer and the image encoding the visual tests need.
  module Render
    # A small, dependency-free PNG encoder for 8-bit RGBA buffers.
    #
    # Visual tests must write a PNG after every unit operation (VISUAL.md §1),
    # including on machines with no image library and no display server, so the
    # encoder is part of the project rather than a dependency. It writes
    # non-interlaced, filter-type-0 images, which every reader accepts.
    #
    #   png = RbBioLab::Render::Png.encode(pixels, width: 4, height: 4)
    #   File.binwrite("frame.png", png)
    #
    module Png
      # PNG file signature.
      SIGNATURE = [137, 80, 78, 71, 13, 10, 26, 10].pack("C*")

      # Colour type 6: truecolour with alpha.
      COLOUR_TYPE_RGBA = 6

      module_function

      # :call-seq:
      #   Png.encode(pixels, width:, height:) -> string
      #
      # Encodes +pixels+ — a binary string of <tt>width * height * 4</tt> bytes
      # in RGBA order, top row first — as PNG bytes. Raises ArgumentError when
      # the buffer size does not match the dimensions.
      def encode(pixels, width:, height:)
        expected = width * height * 4
        if pixels.bytesize != expected
          raise ArgumentError,
                "expected #{expected} bytes for #{width}x#{height} RGBA, got #{pixels.bytesize}"
        end

        raw = +""
        height.times do |y|
          raw << 0.chr
          raw << pixels.byteslice(y * width * 4, width * 4)
        end

        SIGNATURE +
          chunk("IHDR", [width, height, 8, COLOUR_TYPE_RGBA, 0, 0, 0].pack("NNC5")) +
          chunk("IDAT", Zlib::Deflate.deflate(raw)) +
          chunk("IEND", "")
      end

      # :call-seq:
      #   Png.solid(width, height, rgba) -> string
      #
      # A single-colour image, used by tests and by placeholder frames.
      def solid(width, height, rgba)
        encode(rgba.pack("C4") * (width * height), width: width, height: height)
      end

      # One PNG chunk: length, type, data, CRC-32 of type and data.
      def chunk(type, data)
        [data.bytesize].pack("N") + type + data + [Zlib.crc32(type + data)].pack("N")
      end

      private_class_method :chunk
    end
  end
end
