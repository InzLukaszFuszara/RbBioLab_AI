# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

module RbBioLab
  module Browser
    # The text the two front ends hand the browser, turned into the shapes the
    # views take. One place, so a span typed into a window and a span typed on
    # the command line cannot come to mean different things.
    module Input
      module_function

      # :call-seq:
      #   locus(text) -> Range
      #
      # A coordinate range written as <tt>start-stop</tt>, half-open. Raises
      # where the text is not a range, because a browser with no range would
      # silently choose one.
      def locus(text)
        return text if text.is_a?(Range)

        start, stop = text.to_s.split("-", 2)
        raise ArgumentError, "a range is written start-stop, e.g. 5225000-5230000" if stop.nil?

        Integer(start.strip, 10)...Integer(stop.strip, 10)
      end

      # :call-seq:
      #   spans(list) -> Array<Array(Integer, Integer)>
      #
      # Spans written as <tt>start-stop</tt>, as a list. A single number is a
      # span of one, so a site and a region can be typed into one field.
      def spans(list)
        Array(list).map do |entry|
          start, stop = entry.to_s.split("-", 2)
          [Integer(start.strip, 10), Integer((stop || start).strip, 10)]
        end
      end

      # :call-seq:
      #   layers(pairs) -> Array<Hash>
      #
      # Track layers written as <tt>kind=start-stop:value</tt>, several
      # features of one kind separated by +|+. The value is optional: a guide
      # or a binding site is a position and carries none.
      def layers(pairs)
        Array(pairs.is_a?(Hash) ? pairs.to_a : pairs).map do |kind, text|
          { kind: kind.to_s.strip.to_sym, features: features(text) }
        end
      end

      # The features of one layer.
      def features(text)
        text.to_s.split("|").map do |entry|
          span, value = entry.split(":", 2)
          start, stop = spans([span]).first
          [start, stop, value.nil? || value.strip.empty? ? nil : Float(value)]
        end
      end

      # :call-seq:
      #   matrix(list) -> Array<Array<Float>>
      #
      # A square matrix written as one row per entry, values separated by +|+.
      # Raises where the rows are not all the length of the matrix, because a
      # ragged contact matrix has no axis.
      def matrix(list)
        rows = Array(list).map { |row| row.to_s.split("|").map { |value| Float(value) } }
        return rows if rows.empty? || rows.all? { |row| row.length == rows.length }

        raise ArgumentError, "a contact matrix is square: #{rows.length} row(s) given"
      end

      # :call-seq:
      #   peaks(list) -> Array<Array(Float, Float)>
      #
      # Spectrum peaks written as <tt>mz|intensity</tt>. A peak with no
      # intensity is given one of 1.0, so a mass list still draws.
      def peaks(list)
        Array(list).map do |entry|
          value, intensity = entry.to_s.split("|", 2)
          [Float(value), intensity.nil? ? 1.0 : Float(intensity)]
        end
      end

      # :call-seq:
      #   variants(list) -> Array<Hash>
      #
      # Variants for the structure view, written as
      # <tt>residue</tt>, <tt>chain:residue</tt> or
      # <tt>chain:residue:label</tt>.
      def variants(list)
        Array(list).map do |entry|
          parts = entry.to_s.split(":")
          if parts.length == 1
            { residue: Integer(parts[0].strip, 10) }
          else
            { chain: parts[0].strip, residue: Integer(parts[1].strip, 10),
              label: parts[2]&.strip }.compact
          end
        end
      end
    end
  end
end
