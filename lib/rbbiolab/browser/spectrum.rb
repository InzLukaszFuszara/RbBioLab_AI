# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require_relative "view"
require_relative "../render/figure"

module RbBioLab
  module Browser
    # The spectrum viewer: peaks with b and y ions annotated against a peptide.
    #
    #   view = RbBioLab::Browser::Spectrum.view(
    #     peaks: [[147.113, 2400.0], [262.140, 900.0]], peptide: "PEPTIDEK", tolerance: 0.02
    #   )
    #
    # Annotating a spectrum is matching masses within a tolerance. That is not
    # an identification: the identification came from a search engine, against a
    # database, at an FDR the engine controlled, and this view draws what that
    # assignment implies so a person can look at it. A peak matching an ion
    # mass by coincidence looks exactly like one that does not.
    module Spectrum
      # Monoisotopic residue masses, in daltons.
      RESIDUES = {
        "G" => 57.02146, "A" => 71.03711, "S" => 87.03203, "P" => 97.05276,
        "V" => 99.06841, "T" => 101.04768, "C" => 103.00919, "L" => 113.08406,
        "I" => 113.08406, "N" => 114.04293, "D" => 115.02694, "Q" => 128.05858,
        "K" => 128.09496, "E" => 129.04259, "M" => 131.04049, "H" => 137.05891,
        "F" => 147.06841, "R" => 156.10111, "Y" => 163.06333, "W" => 186.07931
      }.freeze

      # Monoisotopic mass of water, lost when the peptide bond forms.
      WATER = 18.010565

      # Mass of a proton, added for each charge.
      PROTON = 1.00727646

      # Default matching tolerance in daltons, which is a setting and is
      # reported with every annotation rather than assumed.
      TOLERANCE = 0.02

      # Said on every annotated spectrum.
      AN_ANNOTATION_IS_A_MASS_MATCH =
        "An annotation is a mass matched within a tolerance. It is not an " \
        "identification: the identification is the search engine's, made against a " \
        "database at an FDR the engine controlled."

      # Said because the database decides what could be identified at all.
      THE_DATABASE_DECIDED_WHAT_COULD_MATCH =
        "A peptide absent from the search database could not be assigned however " \
        "good its spectrum is. The peptides spanning an edit are the ones a " \
        "reference database lacks."

      # Said where a modification is given.
      A_MODIFICATION_MOVES_EVERY_ION_AFTER_IT =
        "A modification shifts every ion that contains the modified residue. A " \
        "ladder that matches up to one residue and stops there is where to look."

      module_function

      # :call-seq:
      #   view(peaks:, peptide:, charge: 1, tolerance: TOLERANCE, width: 1000) -> Browser::View
      #
      # +peaks+ is an array of <tt>[m/z, intensity]</tt> pairs. Every peak is
      # drawn; the annotated ones are drawn apart from the rest, and the table
      # says how much of the ladder was found, because a spectrum matching three
      # ions of twelve is a spectrum worth looking at twice.
      def view(peaks:, peptide:, charge: 1, tolerance: TOLERANCE, width: 1000)
        sequence = peptide.to_s.upcase.strip
        raise ArgumentError, "a spectrum is annotated against a peptide" if sequence.empty?

        unknown = sequence.chars.reject { |residue| RESIDUES.key?(residue) }
        raise ArgumentError, "unknown residue(s) #{unknown.uniq.join(", ")}" if unknown.any?

        ions = ladder(sequence, charge: charge)
        matched = annotate(Array(peaks), ions, tolerance: tolerance)
        View.new(title: title(sequence, matched, ions), columns: %w[ION SERIES MZ MATCHED],
                 rows: rows(ions, matched), notes: notes(matched, ions),
                 figure: frame(Array(peaks), matched, width))
      end

      # :call-seq:
      #   ladder(peptide, charge: 1) -> Array<Hash>
      #
      # The b and y ions of a peptide at one charge: +:name+, +:series+,
      # +:index+ and +:mz+. The ladder is arithmetic from the residue masses,
      # not a prediction of which ions a collision cell would produce.
      def ladder(peptide, charge: 1)
        residues = peptide.to_s.upcase.chars
        z = [Integer(charge), 1].max
        ions = []
        (1...residues.length).each do |index|
          front = residues.first(index).sum { |residue| RESIDUES.fetch(residue) }
          back = residues.last(residues.length - index).sum { |residue| RESIDUES.fetch(residue) }
          ions << { name: "b#{index}", series: :b, index: index, mz: mz(front, z) }
          ions << { name: "y#{residues.length - index}", series: :y,
                    index: residues.length - index, mz: mz(back + WATER, z) }
        end
        ions.sort_by { |ion| ion[:mz] }
      end

      # :call-seq:
      #   mz(mass, charge) -> Float
      #
      # The m/z of a neutral fragment mass at a charge.
      def mz(mass, charge) = ((mass + (charge * PROTON)) / charge).round(5)

      # :call-seq:
      #   annotate(peaks, ions, tolerance:) -> Array<Hash>
      #
      # The peaks that match an ion within +tolerance+ daltons, each with the
      # ion it matched and the difference. Where two ions are within tolerance
      # of one peak the nearer is taken, and the other stays unmatched rather
      # than both being claimed.
      def annotate(peaks, ions, tolerance: TOLERANCE)
        peaks.filter_map do |value, intensity|
          near = ions.min_by { |ion| (ion[:mz] - value.to_f).abs }
          next if near.nil? || (near[:mz] - value.to_f).abs > tolerance

          { mz: value.to_f, intensity: intensity.to_f, ion: near[:name], series: near[:series],
            difference: (value.to_f - near[:mz]).round(5) }
        end
      end

      # :call-seq:
      #   series_found(matched, series) -> Integer
      #
      # How many ions of one series were matched.
      def series_found(matched, series)
        Array(matched).count { |peak| peak[:series] == series }
      end

      # The heading: how much of the ladder is present.
      def title(sequence, matched, ions)
        "#{matched.length} of #{ions.length} ion(s) matched for #{sequence} " \
          "(b: #{series_found(matched, :b)}, y: #{series_found(matched, :y)})"
      end

      # One row per ion, matched or not, because the gaps are the information.
      def rows(ions, matched)
        found = matched.to_h { |peak| [peak[:ion], peak] }
        ions.map do |ion|
          peak = found[ion[:name]]
          [ion[:name], ion[:series].to_s, format("%.4f", ion[:mz]),
           peak.nil? ? "no" : "yes, #{format("%+.4f", peak[:difference])} Da"]
        end
      end

      # The sentences that travel with the spectrum.
      def notes(matched, ions)
        sentences = [AN_ANNOTATION_IS_A_MASS_MATCH, THE_DATABASE_DECIDED_WHAT_COULD_MATCH]
        if matched.length < ions.length / 3.0
          sentences << "Under a third of the ladder matched. A spectrum this sparse supports " \
                       "the assignment weakly, whatever score came with it."
        end
        sentences << A_MODIFICATION_MOVES_EVERY_ION_AFTER_IT
        sentences
      end

      # The frame: every peak as a bar, the annotated ones highlighted, over a
      # baseline. The m/z axis is the width and the intensity the height, each
      # scaled to this spectrum's own maximum.
      def frame(peaks, matched, width)
        figure = Render::Figure.new(width: width, height: 320)
        return figure if peaks.empty?

        values = peaks.map { |value, _| value.to_f }
        top = peaks.map { |_, intensity| intensity.to_f }.max
        low = values.min
        span = [values.max - low, 1.0].max
        annotated = matched.map { |peak| peak[:mz] }
        figure.rule(300, from: 10, to: width - 10)
        peaks.each do |value, intensity|
          x = 10 + (((value.to_f - low) / span) * (width - 20)).round
          height = ((intensity.to_f / [top, 1e-9].max) * 270).round
          colour = annotated.include?(value.to_f) ? Render::Figure::HIGHLIGHT : Render::Figure::PLAIN
          figure.bar(x, height, colour, width: 2, baseline: 300)
        end
        figure
      end

      private_class_method :title, :rows, :notes, :frame
    end
  end
end
