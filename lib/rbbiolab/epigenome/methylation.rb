# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require_relative "../errors"
require_relative "../evidence"
require_relative "../sequence"
require_relative "cell_type"
require_relative "track"

module RbBioLab
  module Epigenome
    # DNA methylation: the CpG islands of a sequence, the methylation a
    # bisulphite experiment measured, the regions where two samples differ, and
    # the imprinted loci where methylation is inherited from one parent.
    #
    # Two rules run through the module. A methylation level is never shown
    # without the coverage behind it, exactly as an editing rate is never shown
    # without its read count: 100% methylated from three reads and 100% from
    # three hundred are different claims. And an imprinting control region is
    # flagged wherever one is touched, because methylation there is the
    # mechanism of a parent-of-origin effect — a reason the germline refusal
    # exists, never a way around it.
    module Methylation
      # Island criteria (Gardiner-Garden and Frommer 1987, J Mol Biol 196:261):
      # over 200 bp, GC content above 50%, and observed CpG at least 0.6 of
      # what the base composition predicts.
      ISLAND = { window: 200, gc: 0.5, ratio: 0.6 }.freeze

      # How far a shore and a shelf reach from an island, in bases. The
      # convention comes from Irizarry et al. 2009 (Nat Genet 41:178), where
      # the tissue-specific differences sat in the shores rather than the
      # islands themselves.
      SHORE = 2_000

      # The assays a methylation call can come from.
      ASSAYS = {
        wgbs: { label: "whole-genome bisulphite sequencing",
                caveat: "bisulphite conversion is chemical: an unconverted read reads " \
                        "as methylated, so the conversion rate belongs with the data.",
                evidence: :replicated },
        em_seq: { label: "enzymatic methyl-seq",
                  caveat: "enzymatic conversion damages DNA less than bisulphite, so " \
                          "coverage is more even, but the two are not interchangeable.",
                  evidence: :published_once },
        rrbs: { label: "reduced-representation bisulphite sequencing",
                caveat: "covers CpG-rich regions only: an absent CpG means the assay " \
                        "did not look there, not that it is unmethylated.",
                evidence: :replicated },
        array: { label: "methylation array (450K, EPIC)",
                 caveat: "measures the probed CpGs alone; a region's level is an " \
                         "average over a handful of probes.",
                 evidence: :replicated }
      }.freeze

      # An imprinted locus and the control region whose methylation carries the
      # parent-of-origin mark. Positions are the GRCh38 coordinates of the
      # control region, rounded to the kilobase: this register is for flagging
      # a design, not for designing a primer.
      IMPRINTED = {
        igf2_h19: {
          label: "H19/IGF2 ICR1", chromosome: "chr11", start: 1_999_000, stop: 2_003_000,
          expressed: "IGF2 paternally, H19 maternally",
          methylated: :paternal,
          disorder: "Beckwith-Wiedemann and Silver-Russell syndromes"
        },
        kcnq1ot1: {
          label: "KCNQ1OT1 ICR2 (KvDMR1)", chromosome: "chr11", start: 2_698_000, stop: 2_701_000,
          expressed: "KCNQ1OT1 paternally, CDKN1C maternally", methylated: :maternal,
          disorder: "Beckwith-Wiedemann syndrome"
        },
        snrpn: {
          label: "SNRPN PWS-IC", chromosome: "chr15", start: 24_954_000, stop: 24_956_000,
          expressed: "SNRPN and the SNORD116 cluster paternally", methylated: :maternal,
          disorder: "Prader-Willi and Angelman syndromes"
        },
        meg3: {
          label: "DLK1-MEG3 IG-DMR", chromosome: "chr14", start: 100_810_000, stop: 100_813_000,
          expressed: "DLK1 paternally, MEG3 maternally", methylated: :paternal,
          disorder: "Temple and Kagami-Ogata syndromes"
        },
        gnas: {
          label: "GNAS A/B DMR", chromosome: "chr20", start: 58_850_000, stop: 58_853_000,
          expressed: "GNAS complex locus, tissue-dependent", methylated: :maternal,
          disorder: "pseudohypoparathyroidism type 1B"
        },
        plagl1: {
          label: "PLAGL1/ZAC1 DMR", chromosome: "chr6", start: 144_006_000, stop: 144_008_000,
          expressed: "PLAGL1 paternally", methylated: :maternal,
          disorder: "transient neonatal diabetes mellitus"
        },
        mest: {
          label: "MEST/PEG1 DMR", chromosome: "chr7", start: 130_490_000, stop: 130_494_000,
          expressed: "MEST paternally", methylated: :maternal,
          disorder: "Silver-Russell syndrome, reported in a minority of cases"
        },
        grb10: {
          label: "GRB10 DMR", chromosome: "chr7", start: 50_780_000, stop: 50_784_000,
          expressed: "GRB10 maternally in most tissues, paternally in brain",
          methylated: :maternal, disorder: "no single disorder is established"
        }
      }.freeze

      # What is said whenever a design touches an imprinting control region.
      # Imprinting is a reason the germline refusal exists: a methylation mark
      # set in the germ line is carried into the next generation, which is
      # exactly what this application will not help anyone do.
      IMPRINTING_WARNING =
        "This region is an imprinting control region: its methylation is inherited from " \
        "one parent and controls expression of the locus. Editing or re-methylating it " \
        "changes a parent-of-origin mark. In somatic cells that is a serious effect to " \
        "be characterised, not a side note; in the germ line it is a heritable change, " \
        "which this application refuses in the safety gate and will not design."

      # A CpG island, with its shores and shelves.
      Island = Struct.new(:chromosome, :start, :stop, :gc, :ratio, :observed, :expected,
                          keyword_init: true) do
        # Length of the island in bases.
        def length = stop - start

        # The island as a person reads it: 1-based and inclusive.
        def locus = "#{chromosome}:#{start + 1}-#{stop}"

        # The island's shores: 2 kb either side, where tissue-specific
        # differences in methylation concentrate.
        def shores
          [[[start - SHORE, 0].max, start], [stop, stop + SHORE]]
        end

        # The island's shelves: the next 2 kb beyond each shore.
        def shelves
          [[[start - (2 * SHORE), 0].max, [start - SHORE, 0].max], [stop + SHORE, stop + (2 * SHORE)]]
        end

        # The island as it is printed: locus, size and composition.
        def to_s
          format("%s:%d-%d  %d bp  GC %.0f%%  CpG obs/exp %.2f",
                 chromosome, start + 1, stop, length, gc * 100, ratio)
        end

        # The island as data, for +--json+.
        def to_h
          { chromosome: chromosome, start: start, stop: stop, length: length,
            gc: gc, cpg_ratio: ratio, observed: observed, expected: expected,
            shores: shores, shelves: shelves }
        end
      end

      # A methylation level read over a region, with the coverage behind it.
      Level = Struct.new(:cell_type, :locus, :assay, :cpgs, :mean, :coverage, :claims,
                         keyword_init: true) do
        # The lines a report prints. The denominator is never dropped.
        def lines
          ["locus:     #{locus}", "cell type: #{cell_type.label}",
           "assay:     #{Methylation.label_for(assay)}",
           "CpGs:      #{cpgs}",
           cpgs.zero? ? "level:     not measured here" : format("level:     %.1f%% methylated", mean * 100),
           coverage ? "coverage:  #{coverage} reads at the median CpG" : "coverage:  not in the file"] +
            claims.map { |claim| "  - #{claim}" }
        end

        # The level as data, for +--json+.
        def to_h
          { cell_type: cell_type.name, locus: locus, assay: assay, cpgs: cpgs,
            mean: mean, coverage: coverage, claims: claims.map(&:to_h) }.compact
        end
      end

      # A region where two samples differ in methylation.
      Region = Struct.new(:chromosome, :start, :stop, :cpgs, :difference, keyword_init: true) do
        # Direction of the change, as a word rather than a sign.
        def direction = difference.positive? ? "gain" : "loss"

        # The region as it is printed.
        def to_s
          format("%s:%d-%d  %d CpG(s)  %s of %.1f points",
                 chromosome, start + 1, stop, cpgs, direction, difference.abs * 100)
        end

        # The region as data, for +--json+.
        def to_h
          { chromosome: chromosome, start: start, stop: stop, cpgs: cpgs,
            difference: difference, direction: direction }
        end
      end

      module_function

      # The label of an assay, or its own name when it is not declared here.
      def label_for(name) = ASSAYS.dig(name.to_s.downcase.to_sym, :label) || name.to_s

      # :call-seq:
      #   Methylation.islands(sequence, chromosome: "seq", offset: 0) -> array of island
      #
      # The CpG islands of a sequence, by the Gardiner-Garden and Frommer
      # criteria: a 200 bp window with GC above 50% and an observed-to-expected
      # CpG ratio of at least 0.6, with adjacent windows merged and each merged
      # island re-checked so that the figures reported are the island's own.
      def islands(sequence, chromosome: "seq", offset: 0)
        bases = sequence.respond_to?(:to_s) ? sequence.to_s.upcase : String(sequence).upcase
        window = ISLAND[:window]
        return [] if bases.length < window

        spans = (0..(bases.length - window)).select { |i| island?(bases[i, window]) }
                                            .map { |i| [i, i + window] }
        merge_spans(spans).filter_map do |(start, stop)|
          piece = bases[start...stop]
          next unless island?(piece)

          island_for(piece, chromosome, start + offset, stop + offset)
        end
      end

      # True when a stretch of sequence meets both island criteria.
      def island?(piece)
        gc = piece.count("GC").fdiv(piece.length)
        return false if gc < ISLAND[:gc]

        ratio = cpg_ratio(piece)
        ratio >= ISLAND[:ratio]
      end

      # The observed-to-expected CpG ratio of a stretch of sequence. With no C
      # or no G the expectation is zero and the ratio is reported as zero
      # rather than as a division by nothing.
      def cpg_ratio(piece)
        expected = piece.count("C") * piece.count("G")
        return 0.0 if expected.zero?

        piece.scan("CG").length * piece.length / expected.to_f
      end

      # An Island built from one stretch of sequence.
      def island_for(piece, chromosome, start, stop)
        Island.new(chromosome: chromosome, start: start, stop: stop,
                   gc: piece.count("GC").fdiv(piece.length), ratio: cpg_ratio(piece),
                   observed: piece.scan("CG").length,
                   expected: (piece.count("C") * piece.count("G")).fdiv(piece.length))
      end

      # Overlapping or touching spans merged into one.
      def merge_spans(spans)
        spans.each_with_object([]) do |(start, stop), merged|
          if merged.last && start <= merged.last[1]
            merged[-1] = [merged.last[0], [merged.last[1], stop].max]
          else
            merged << [start, stop]
          end
        end
      end

      # :call-seq:
      #   Methylation.read(path, cell_type:, assay: :wgbs, coverage_column: nil) -> track
      #
      # Reads a per-CpG methylation file in bedGraph form, where the value is
      # the methylated percentage. +coverage_column+ names a further column
      # holding the read count at that CpG, which Bismark and modkit both
      # write; when it is given the coverage travels with the data, and the
      # level reported later carries its denominator.
      def read(path, cell_type:, assay: :wgbs, coverage_column: nil)
        evidence = ASSAYS.dig(assay.to_s.to_sym, :evidence) || :published_once
        track = Track.read_bed_graph(path, cell_type: cell_type, assay: assay,
                                           evidence: evidence, source: File.basename(path))
        return track unless coverage_column

        with_coverage(path, track, coverage_column)
      end

      # The same track with the read count of each CpG kept in the interval's
      # name, so nothing downstream can print a level without it.
      def with_coverage(path, track, column)
        rows = File.readlines(path, chomp: true).reject do |line|
          line.strip.empty? || line.start_with?("#", "track", "browser")
        end
        counts = rows.map { |line| line.split(/\t|\s+/)[column] }
        intervals = track.intervals.each_with_index.map do |interval, index|
          Interval.new(**interval.to_h, name: "coverage=#{counts[index]}")
        end
        Track.new(cell_type: track.cell_type, assay: track.assay, intervals: intervals,
                  source: track.source, evidence: track.evidence, path: path)
      end

      # :call-seq:
      #   Methylation.level(track, chromosome:, start:, stop:, cell_type:) -> level
      #
      # The mean methylation of the CpGs a region holds, with the number of
      # CpGs and the median coverage beside it. A region the assay did not
      # cover is reported as not measured, never as unmethylated: the two look
      # the same in a file and mean opposite things.
      def level(track, chromosome:, start:, stop:, cell_type:)
        cell = CellType.agree!(track.cell_type, cell_type)
        sites = track.overlapping(chromosome, start, stop)
        mean = sites.empty? ? nil : sites.sum { |site| site.value.to_f }.fdiv(sites.length) / 100.0
        claims = [level_claim(track, sites, mean)]
        imprinted(chromosome, start, stop).each do |locus|
          claims << Evidence.claim("#{locus[:label]}: #{IMPRINTING_WARNING}", :replicated,
                                   source: "imprinted-locus register", biosample: cell.label)
        end
        Level.new(cell_type: cell, locus: "#{chromosome}:#{start + 1}-#{stop}", assay: track.assay,
                  cpgs: sites.length, mean: mean, coverage: median_coverage(sites), claims: claims)
      end

      # The claim a set of CpGs makes about a region.
      def level_claim(track, sites, mean)
        if sites.empty?
          track.claim("the assay covered no CpG in this region: not measured here, " \
                      "which is not the same as unmethylated")
        else
          track.claim(format("mean methylation %.1f%% over %d CpG(s)", mean * 100, sites.length))
        end
      end

      # The median read count over a set of CpGs, or nil when the file carried
      # no coverage column.
      def median_coverage(sites)
        counts = sites.filter_map { |site| site.name.to_s[/coverage=(\d+)/, 1]&.to_i }
        return nil if counts.empty?

        sorted = counts.sort
        sorted[sorted.length / 2]
      end

      # :call-seq:
      #   Methylation.differences(first, second, minimum: 0.2, cpgs: 3) -> array
      #
      # The regions where two per-CpG tracks differ by at least +minimum+
      # (0.2 is twenty percentage points) over at least +cpgs+ consecutive
      # measured CpGs. Each track carries its own biosample, and the caller
      # reports both: a difference between two cell types is a different
      # statement from a difference between a treated and an untreated sample
      # of one, and only the caller knows which comparison was made.
      def differences(first, second, minimum: 0.2, cpgs: 3)
        index = second.intervals.to_h { |site| [[site.chromosome, site.start], site.value.to_f] }
        changed = first.intervals.filter_map do |site|
          other = index[[site.chromosome, site.start]]
          next if other.nil?

          difference = (site.value.to_f - other) / 100.0
          [site, difference] if difference.abs >= minimum
        end
        group(changed, cpgs)
      end

      # Consecutive changed CpGs grouped into regions of at least +minimum+
      # sites, all changing in the same direction.
      def group(changed, minimum)
        runs = changed.chunk_while do |(a, first), (b, second)|
          a.chromosome == b.chromosome && first.positive? == second.positive?
        end
        runs.filter_map do |run|
          next if run.length < minimum

          sites = run.map(&:first)
          Region.new(chromosome: sites.first.chromosome, start: sites.first.start,
                     stop: sites.last.stop, cpgs: sites.length,
                     difference: run.sum { |(_, difference)| difference } / run.length)
        end
      end

      # :call-seq:
      #   Methylation.imprinted(chromosome, start, stop) -> array of hash
      #
      # The imprinting control regions a query region touches.
      def imprinted(chromosome, start, stop)
        IMPRINTED.values.select do |locus|
          locus[:chromosome] == chromosome && locus[:start] < stop && start < locus[:stop]
        end
      end

      # :call-seq:
      #   Methylation.imprinted?(chromosome, start, stop) -> boolean
      #
      # Whether a region touches an imprinting control region at all.
      def imprinted?(chromosome, start, stop) = !imprinted(chromosome, start, stop).empty?

      # The imprinted loci the register holds.
      def imprinted_loci = IMPRINTED.values
    end
  end
end
