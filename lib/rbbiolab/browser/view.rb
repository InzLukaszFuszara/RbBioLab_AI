# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

module RbBioLab
  module Browser
    # One view: a title, a table of what is drawn, the sentences that go with
    # it, and the frame.
    View = Struct.new(:title, :columns, :rows, :notes, :figure, keyword_init: true) do
      # The view's table and sentences, without the frame.
      def to_h = { title: title, columns: columns, rows: rows, notes: notes }

      # The frame as a PNG, or +nil+ where the view drew nothing.
      def png = figure&.png

      # :call-seq:
      #   write(path) -> Integer
      #
      # Writes the frame to +path+ and returns the number of bytes written.
      # Nothing is written where there is no frame.
      def write(path)
        image = png
        return 0 if image.nil?

        File.binwrite(path, image)
      end
    end
  end
end
