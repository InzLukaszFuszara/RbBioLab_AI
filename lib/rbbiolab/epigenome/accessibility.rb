# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require_relative "../errors"
require_relative "../evidence"
require_relative "cell_type"
require_relative "track"

module RbBioLab
  module Epigenome
    # Chromatin accessibility: whether the protein has to reach the DNA through
    # a nucleosome, and in which cells.
    #
    # Accessibility is the measurement that decides most often whether a guide
    # with a good sequence score works at all, and it is also the measurement
    # most often quoted without its biosample. A locus open in K562 and closed
    # in a CD34+ cell is one locus and two answers; which one is right depends
    # entirely on what is being edited.
    #
    #   finding = RbBioLab::Epigenome::Accessibility.at(
    #     track, chromosome: "chr11", start: 5_227_000, stop: 5_227_100, cell_type: :hspc
    #   )
    #   finding.open?  # => true
    #
    module Accessibility
      # The assays this version reads, and what each one resolves.
      ASSAYS = {
        dnase: {
          label: "DNase-seq", resolves: "hypersensitive sites, the classic open-chromatin assay",
          caveat: "needs many cells; a footprint is not resolved at single-site level " \
                  "without very deep sequencing.",
          evidence: :replicated
        },
        atac: {
          label: "ATAC-seq", resolves: "open chromatin from as few as 500 cells",
          caveat: "mitochondrial reads dominate unless the library was treated; the " \
                  "peak set depends on the signal threshold the caller used.",
          evidence: :replicated
        },
        scatac: {
          label: "single-cell ATAC-seq",
          resolves: "open chromatin per cell, so a mixed population can be separated",
          caveat: "each cell gives a sparse profile; a peak in a cluster is an " \
                  "aggregate of cells, and the clustering is a model, not a measurement.",
          evidence: :published_once
        },
        nucleosome: {
          label: "MNase-seq nucleosome occupancy",
          resolves: "where nucleosomes sit, which is what v2.2.0 scores a cut site against",
          caveat: "positions are an average over the population; a well-positioned " \
                  "nucleosome in the average can be fuzzy in any one cell.",
          evidence: :replicated
        }
      }.freeze

      # What the application says about accessibility at one region.
      Finding = Struct.new(:cell_type, :locus, :assay, :peaks, :fraction, :summit_distance,
                           :claims, keyword_init: true) do
        # True when any peak covers the region.
        def open? = !peaks.empty?

        # The lines a report or a window prints.
        def lines
          ["locus:     #{locus}", "cell type: #{cell_type.label}",
           "assay:     #{Accessibility.label_for(assay)}",
           "peaks:     #{peaks.length}",
           format("covered:   %.1f%% of the region", fraction * 100)] +
            (summit_distance ? ["summit:    #{summit_distance} bp from the region's midpoint"] : []) +
            claims.map { |claim| "  - #{claim}" }
        end

        # The finding as data, for +--json+.
        def to_h
          { cell_type: cell_type.name, locus: locus, assay: assay, open: open?,
            peaks: peaks.map(&:to_h), covered_fraction: fraction,
            summit_distance: summit_distance, claims: claims.map(&:to_h) }.compact
        end
      end

      module_function

      # :call-seq:
      #   Accessibility.assay(name) -> hash
      #
      # The declaration of one assay.
      def assay(name)
        ASSAYS[name.to_s.downcase.to_sym] ||
          raise(UnknownComponentError,
                "unknown accessibility assay #{name.inspect}; known: #{ASSAYS.keys.join(", ")}")
      end

      # The label of an assay, or its own name when it is not declared here.
      def label_for(name) = ASSAYS.dig(name.to_s.downcase.to_sym, :label) || name.to_s

      # :call-seq:
      #   Accessibility.at(track, chromosome:, start:, stop:, cell_type:) -> finding
      #
      # Whether the region is accessible in +cell_type+, as the track measured
      # it. The cell type is required, and a track measured in another
      # biosample is refused rather than reported: this is the one question
      # where an answer from the wrong cells is indistinguishable from the
      # right one.
      def at(track, chromosome:, start:, stop:, cell_type:)
        cell = CellType.agree!(track.cell_type, cell_type)
        peaks = track.overlapping(chromosome, start, stop)
        fraction = track.covered_fraction(chromosome, start, stop)
        claims = [accessibility_claim(track, peaks, fraction)]
        caveat = ASSAYS.dig(track.assay, :caveat)
        claims << Evidence.claim(caveat, :replicated, biosample: cell.label) if caveat
        Finding.new(cell_type: cell, locus: "#{chromosome}:#{start + 1}-#{stop}",
                    assay: track.assay, peaks: peaks, fraction: fraction,
                    summit_distance: summit_distance(peaks, start, stop), claims: claims)
      end

      # The claim a peak set makes about the region, which is deliberately not
      # a number: a peak caller's threshold is not an efficiency.
      def accessibility_claim(track, peaks, fraction)
        if peaks.empty?
          track.claim("no accessible peak covers the region; expect the locus to be " \
                      "closed in these cells, which is a reason for low editing that " \
                      "no sequence score shows")
        else
          track.claim(format("the region is accessible: %d peak(s), %.1f%% of it covered",
                             peaks.length, fraction * 100))
        end
      end

      # How far the nearest peak summit sits from the middle of the region, in
      # bases, or nil when the format carried no summit. narrowPeak records the
      # summit as an offset from the peak start, which Track keeps in the
      # interval's name.
      def summit_distance(peaks, start, stop)
        middle = (start + stop) / 2
        offsets = peaks.filter_map do |peak|
          offset = peak.name.to_s[/summit\+(\d+)/, 1]
          (peak.start + Integer(offset) - middle).abs if offset
        end
        offsets.min
      end
    end
  end
end
