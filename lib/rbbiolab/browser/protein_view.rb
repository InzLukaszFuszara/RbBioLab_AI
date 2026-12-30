# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require_relative "view"
require_relative "../render/figure"

module RbBioLab
  module Browser
    # The linear protein view: domains, PTM sites, epitopes and the peptide
    # coverage of a mass-spectrometry run, on one ruler.
    #
    #   view = RbBioLab::Browser::ProteinView.view(
    #     length: 480, domains: [{ name: "kinase", start: 40, stop: 300 }],
    #     ptms: [{ site: 221, kind: "phospho" }], epitopes: [{ start: 101, stop: 115 }],
    #     coverage: [[40, 120], [300, 480]], edit_region: (121..180)
    #   )
    #
    # The reason the four tracks share a ruler is the question they answer
    # together: whether the run could have seen the part of the protein the edit
    # changes. A region with no peptide over it is **unmeasured**, which is a
    # different finding from a region measured and unchanged, and the view says
    # which one it is looking at.
    module ProteinView
      # The track order, top to bottom.
      TRACKS = %i[domains ptms epitopes coverage].freeze

      # Colour of a domain.
      DOMAIN = [118, 158, 196, 255].freeze
      # Colour of a PTM site.
      PTM = [226, 112, 92, 255].freeze
      # Colour of an epitope.
      EPITOPE = [196, 148, 226, 255].freeze
      # Colour of a region peptides covered.
      COVERED = [92, 186, 140, 255].freeze
      # Colour of the region an edit changes.
      EDIT = [240, 196, 92, 255].freeze

      # The sentence this whole view exists to make visible.
      UNCOVERED_IS_UNMEASURED =
        "A region with no peptide over it is unmeasured, not unchanged. The run " \
        "reports the edited and the unedited protein identically there."

      # Said where a PTM is drawn.
      A_SITE_IS_NOT_AN_OCCUPANCY =
        "A PTM site is a position that has been reported as modified. How much of " \
        "the protein carries it in this sample is an occupancy measurement, which " \
        "neither the catalogue nor this view holds."

      # Said where an epitope is drawn.
      AN_EPITOPE_IS_A_PREDICTION_OR_A_MEASUREMENT =
        "An epitope drawn here is as good as where it came from: a predictor's " \
        "output and a measured ligandome peptide look the same on a ruler, and the " \
        "evidence level that distinguishes them stays with the source."

      module_function

      # :call-seq:
      #   view(length:, domains: [], ptms: [], epitopes: [], coverage: [],
      #        edit_region: nil, width: 1000) -> Browser::View
      #
      # +coverage+ is an array of <tt>[start, stop]</tt> residue spans the run's
      # peptides covered. +edit_region+ is the residues the edit changes, which
      # is checked against the coverage.
      def view(length:, domains: [], ptms: [], epitopes: [], coverage: [], edit_region: nil,
               width: 1000)
        residues = Integer(length)
        raise ArgumentError, "a protein view needs a length in residues" unless residues.positive?

        spans = Array(coverage).map { |start, stop| [start.to_i, stop.to_i] }
        View.new(title: title(residues, spans, edit_region),
                 columns: %w[TRACK ITEMS SPAN MEANS],
                 rows: rows(domains, ptms, epitopes, spans, residues),
                 notes: notes(ptms, epitopes, edit_region, spans),
                 figure: frame(residues, domains: domains, ptms: ptms, epitopes: epitopes,
                                         spans: spans, region: edit_region, width: width))
      end

      # :call-seq:
      #   covered_fraction(spans, length) -> Float
      #
      # The fraction of the protein the peptides cover, counting each residue
      # once however many peptides covered it.
      def covered_fraction(spans, length)
        return 0.0 if length.to_i <= 0

        residues = Array(spans).flat_map { |start, stop| (start.to_i..stop.to_i).to_a }.uniq
        residues.count { |residue| residue.between?(1, length) }.to_f / length
      end

      # :call-seq:
      #   covers?(spans, region) -> Boolean
      #
      # Whether any peptide span covers any residue of +region+.
      def covers?(spans, region)
        return false if region.nil?

        wanted = region.is_a?(Range) ? region : (region.to_i..region.to_i)
        Array(spans).any? { |start, stop| wanted.any? { |residue| residue.between?(start.to_i, stop.to_i) } }
      end

      # The heading, which leads with the question the view answers.
      def title(residues, spans, region)
        percentage = (covered_fraction(spans, residues) * 100).round
        head = "#{residues} residue(s), #{percentage}% covered by peptides"
        return head if region.nil?

        "#{head}; the edited region is #{covers?(spans, region) ? "covered" : "not covered"}"
      end

      # One row per track.
      def rows(domains, ptms, epitopes, spans, residues)
        [["domains", Array(domains).length.to_s, span_text(domains),
          "the architecture the edit sits in"],
         ["ptms", Array(ptms).length.to_s, site_text(ptms),
          "positions reported as modified, without an occupancy"],
         ["epitopes", Array(epitopes).length.to_s, span_text(epitopes),
          "predicted or measured, as their source says"],
         ["coverage", Array(spans).length.to_s,
          "#{(covered_fraction(spans, residues) * 100).round}% of the protein",
          "what the run could have seen at all"]]
      end

      # The residue range a set of spans occupies, as text.
      def span_text(items)
        starts = Array(items).map { |item| (item[:start] || item[0]).to_i }
        stops = Array(items).map { |item| (item[:stop] || item[1]).to_i }
        return "\u2014" if starts.empty?

        "#{starts.min}-#{stops.max}"
      end

      # The residue positions of a set of sites, as text.
      def site_text(items)
        sites = Array(items).map { |item| (item[:site] || item[0]).to_i }
        sites.empty? ? "\u2014" : sites.sort.join(", ")
      end

      # The sentences that travel with the frame.
      def notes(ptms, epitopes, region, spans)
        sentences = [UNCOVERED_IS_UNMEASURED]
        sentences << A_SITE_IS_NOT_AN_OCCUPANCY if Array(ptms).any?
        sentences << AN_EPITOPE_IS_A_PREDICTION_OR_A_MEASUREMENT if Array(epitopes).any?
        unless region.nil? || covers?(spans, region)
          sentences << "No peptide covers the edited region, so this run says nothing about " \
                       "it. Changing the protease is what changes that, not reading the " \
                       "result harder."
        end
        sentences
      end

      # The frame: four bands on one ruler, with the edited region marked
      # through all of them so the coverage question is visible at a glance.
      def frame(residues, domains:, ptms:, epitopes:, spans:, region:, width:)
        band = 30
        figure = Render::Figure.new(width: width, height: (TRACKS.length * band) + 20)
        mark_edit(figure, region, residues, width) unless region.nil?
        ruler = { residues: residues, width: width }
        place(figure, domains, top: 0, rgba: DOMAIN, **ruler)
        place(figure, Array(ptms).map { |ptm| { start: ptm[:site], stop: ptm[:site] } },
              top: band, rgba: PTM, **ruler)
        place(figure, epitopes, top: band * 2, rgba: EPITOPE, **ruler)
        place(figure, Array(spans).map { |start, stop| { start: start, stop: stop } },
              top: band * 3, rgba: COVERED, **ruler)
        figure
      end

      # The edited region, drawn behind every track.
      def mark_edit(figure, region, residues, width)
        wanted = region.is_a?(Range) ? region : (region.to_i..region.to_i)
        x0 = ((wanted.first.to_f / residues) * width).floor
        x1 = [((wanted.last.to_f / residues) * width).ceil, x0 + 2].max
        figure.rectangle(x0, 0, x1 - x0, figure.height, EDIT)
      end

      # One track's items, placed on the ruler.
      def place(figure, items, residues:, width:, top:, rgba:)
        Array(items).each do |item|
          start = (item[:start] || item[0]).to_i
          stop = (item[:stop] || item[1] || start).to_i
          x0 = ((start.to_f / residues) * width).floor
          x1 = [((stop.to_f / residues) * width).ceil, x0 + 2].max
          figure.rectangle(x0, top + 6, x1 - x0, 18, rgba)
        end
      end

      private_class_method :title, :rows, :span_text, :site_text, :notes, :frame, :mark_edit,
                           :place
    end
  end
end
