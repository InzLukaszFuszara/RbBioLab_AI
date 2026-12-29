# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require_relative "../lab"

module RbBioLab
  module Lab
    # A very small PDF writer, with no gem behind it.
    #
    #   bytes = RbBioLab::Lab::Pdf.document([
    #     { text: "Experiment 12", size: 18 },
    #     { text: "Editing rate 61.2 % of 4,208 reads" }
    #   ])
    #
    # This writes the one kind of PDF a laboratory report needs: text in a
    # single standard font, on A4 pages, with the cross-reference table a
    # reader needs to open the file. It does not do images, tables, colour or
    # Unicode beyond WinAnsi — a report that needs those is better served by
    # the HTML export, and this one exists so an archive copy never depends on
    # a library being installed years later.
    module Pdf
      # A4 in PostScript points.
      PAGE_WIDTH = 595
      # A4 height in points.
      PAGE_HEIGHT = 842
      # Left and right margin.
      MARGIN = 56
      # Baseline of the first line on a page.
      TOP = PAGE_HEIGHT - MARGIN
      # Space below the last line before a new page starts.
      BOTTOM = MARGIN
      # Body text size, in points.
      BODY_SIZE = 11
      # Line height as a multiple of the text size.
      LEADING = 1.45
      # Characters per line at BODY_SIZE, for Helvetica at this width.
      WRAP = 92

      module_function

      # :call-seq:
      #   Pdf.document(lines) -> string
      #
      # The bytes of a PDF holding +lines+, each a hash with +:text+ and an
      # optional +:size+ and +:gap+. Long text is wrapped; a line that does not
      # fit on the page starts a new one.
      def document(lines)
        pages = paginate(lines)
        objects = build_objects(pages)
        assemble(objects)
      end

      # :call-seq:
      #   Pdf.escape(text) -> string
      #
      # Text as a PDF literal string: WinAnsi, with the three characters that
      # end a string escaped and anything outside the encoding replaced.
      def escape(text)
        text.to_s.unicode_normalize(:nfkd).encode(
          "WINDOWS-1252", invalid: :replace, undef: :replace, replace: "?"
        ).gsub("\\", "\\\\\\\\").gsub("(", "\\(").gsub(")", "\\)")
      end

      # :call-seq:
      #   Pdf.wrap(text, size) -> array
      #
      # +text+ broken into lines that fit the page width at this size.
      def wrap(text, size)
        width = (WRAP * BODY_SIZE / size.to_f).floor
        words = text.to_s.split
        return [""] if words.empty?

        words.each_with_object([+""]) do |word, acc|
          if acc.last.empty?
            acc[-1] = word.dup
          elsif acc.last.length + 1 + word.length <= width
            acc[-1] = "#{acc.last} #{word}"
          else
            acc << word.dup
          end
        end
      end

      # The lines split into pages of text operations.
      def paginate(lines)
        pages = [[]]
        baseline = TOP
        lines.each do |line|
          size = line[:size] || BODY_SIZE
          step = (size * LEADING).round
          wrap(line[:text], size).each do |text|
            if baseline - step < BOTTOM
              pages << []
              baseline = TOP
            end
            pages.last << { text: text, size: size, baseline: baseline }
            baseline -= step
          end
          baseline -= line[:gap] || 0
        end
        pages
      end

      # The content stream of one page.
      def content_for(page)
        operations = page.map do |item|
          "BT /F1 #{item[:size]} Tf #{MARGIN} #{item[:baseline]} Td (#{escape(item[:text])}) Tj ET"
        end
        operations.join("\n")
      end

      # Every object of the document, in order, as strings without their
      # offsets: catalogue, page tree, font, then a page and a stream for each.
      def build_objects(pages)
        page_ids = pages.each_index.map { |index| 4 + (index * 2) }
        objects = [
          "<< /Type /Catalog /Pages 2 0 R >>",
          "<< /Type /Pages /Kids [#{page_ids.map { |id| "#{id} 0 R" }.join(" ")}] " \
          "/Count #{pages.length} >>",
          "<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica /Encoding /WinAnsiEncoding >>"
        ]
        pages.each_with_index do |page, index|
          stream = content_for(page)
          objects << "<< /Type /Page /Parent 2 0 R /MediaBox [0 0 #{PAGE_WIDTH} #{PAGE_HEIGHT}] " \
                     "/Resources << /Font << /F1 3 0 R >> >> /Contents #{page_ids[index] + 1} 0 R >>"
          objects << "<< /Length #{stream.bytesize} >>\nstream\n#{stream}\nendstream"
        end
        objects
      end

      # The objects written out with a cross-reference table and trailer.
      def assemble(objects)
        out = +"%PDF-1.4\n"
        offsets = objects.each_with_index.map do |object, index|
          offset = out.bytesize
          out << "#{index + 1} 0 obj\n#{object}\nendobj\n"
          offset
        end
        start = out.bytesize
        out << "xref\n0 #{objects.length + 1}\n0000000000 65535 f \n"
        offsets.each { |offset| out << format("%010d 00000 n \n", offset) }
        out << "trailer\n<< /Size #{objects.length + 1} /Root 1 0 R >>\n"
        out << "startxref\n#{start}\n%%EOF\n"
        out.b
      end
    end
  end
end
