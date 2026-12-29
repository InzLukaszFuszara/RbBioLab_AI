# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require_relative "../errors"
require_relative "../evidence"
require_relative "cell_type"
require_relative "track"

module RbBioLab
  module Epigenome
    # The three-dimensional organisation of the genome: contact domains, the
    # loops inside them, and the CTCF sites that anchor both.
    #
    # Architecture answers a question the linear annotation cannot: whether an
    # element and a promoter are in the same compartment at all. An enhancer
    # 300 kb away inside the same domain can drive a gene, and one 20 kb away
    # across a boundary often cannot. It is also where editing has a failure
    # mode of its own — deleting a boundary can expose a gene to enhancers that
    # were never meant to reach it.
    #
    # CTCF orientation is kept because it is the part most often dropped. Loops
    # form between convergent pairs; a divergent pair of exactly the same
    # motifs does not anchor the same loop, so a site without its strand is
    # half a measurement.
    module Architecture
      # The assays this version reads, with what each resolves.
      ASSAYS = {
        hi_c: { label: "Hi-C", resolves: "domains and compartments genome-wide",
                caveat: "resolution depends on sequencing depth; a 5 kb map and a " \
                        "50 kb map disagree about where a boundary is.",
                evidence: :replicated },
        micro_c: { label: "Micro-C", resolves: "fine structure, down to the nucleosome",
                   caveat: "needs very deep sequencing; published maps exist for a " \
                           "handful of cell types only.", evidence: :published_once },
        chia_pet: { label: "ChIA-PET", resolves: "loops anchored by one named protein",
                    caveat: "sees only contacts involving the protein pulled down.",
                    evidence: :published_once },
        capture_c: { label: "Capture Hi-C", resolves: "contacts of chosen promoters",
                     caveat: "says nothing about regions the capture did not target.",
                     evidence: :published_once }
      }.freeze

      # What a pair of CTCF motifs does, by their orientations. Rao et al. 2014
      # (Cell 159:1665) found loop anchors overwhelmingly convergent; the
      # cohesin extrusion model is the explanation, and it is a model.
      ORIENTATIONS = {
        convergent: "the motifs face each other: the arrangement at the great majority " \
                    "of published loop anchors, and the one extrusion predicts will stop " \
                    "cohesin.",
        divergent: "the motifs face away from each other: this pair does not anchor a " \
                   "loop between them, whatever the sequence looks like.",
        tandem: "the motifs point the same way: one may anchor a loop with a site " \
                "further along, but not with the other member of this pair."
      }.freeze

      # What is said when an edit would remove or disrupt a domain boundary.
      BOUNDARY_WARNING =
        "This region holds a contact-domain boundary. Deleting or disrupting a boundary " \
        "can let enhancers of one domain reach promoters of the next, which is how " \
        "boundary deletions cause limb malformations and how a benign-looking deletion " \
        "produces an effect several hundred kilobases away. The effect is not visible in " \
        "a sequence or an off-target scan: it is tested by measuring expression of the " \
        "genes on both sides."

      # A CTCF site: where it is, which way the motif points, and how strong
      # the evidence for occupancy is.
      Site = Struct.new(:chromosome, :start, :stop, :strand, :score, keyword_init: true) do
        # The site as it is printed.
        def to_s
          format("%s:%d-%d  motif %s%s", chromosome, start + 1, stop, strand || "?",
                 score ? format("  score %.1f", score) : "")
        end

        # The site as data, for +--json+.
        def to_h
          { chromosome: chromosome, start: start, stop: stop, strand: strand, score: score }.compact
        end
      end

      # What the application says about two positions in one biosample.
      Relation = Struct.new(:cell_type, :from, :to, :same_domain, :boundaries, :loops,
                            :claims, keyword_init: true) do
        # True when both positions fall inside one contact domain.
        def same_domain? = same_domain

        # The lines a report prints.
        def lines
          ["cell type: #{cell_type.label}", "from:      #{from}", "to:        #{to}",
           "domain:    #{same_domain ? "the same contact domain" : "different domains, or no domain called"}",
           "boundaries between them: #{boundaries}",
           "loops linking them:      #{loops}"] + claims.map { |claim| "  - #{claim}" }
        end

        # The relation as data, for +--json+.
        def to_h
          { cell_type: cell_type.name, from: from, to: to,
            same_domain: same_domain, boundaries: boundaries, loops: loops,
            claims: claims.map(&:to_h) }
        end
      end

      module_function

      # The label of an assay, or its own name when it is not declared here.
      def label_for(name) = ASSAYS.dig(name.to_s.downcase.to_sym, :label) || name.to_s

      # :call-seq:
      #   Architecture.read_domains(path, cell_type:, assay: :hi_c) -> track
      #
      # Reads called contact domains or TADs from BED, one interval per domain.
      def read_domains(path, cell_type:, assay: :hi_c)
        Track.read_bed(path, cell_type: cell_type, assay: assay, source: File.basename(path),
                             evidence: ASSAYS.dig(assay.to_s.to_sym, :evidence) || :published_once)
      end

      # :call-seq:
      #   Architecture.read_ctcf(path, cell_type:) -> array of site
      #
      # Reads CTCF motif occurrences from BED6. A row without a strand is
      # refused: an unoriented CTCF site cannot answer the only architectural
      # question the site is asked, which is which way it faces.
      def read_ctcf(path, cell_type:)
        CellType.require!(cell_type)
        Track.read_bed(path, cell_type: cell_type, assay: :ctcf).intervals.map do |interval|
          unless interval.strand
            raise FormatError,
                  "#{interval.locus} has no strand: a CTCF site without its motif " \
                  "orientation cannot be paired, because a convergent pair and a " \
                  "divergent pair are not the same site"
          end

          Site.new(chromosome: interval.chromosome, start: interval.start, stop: interval.stop,
                   strand: interval.strand, score: interval.value)
        end
      end

      # :call-seq:
      #   Architecture.read_loops(path, cell_type:) -> array of array
      #
      # Reads loop calls from BEDPE: both anchors of each loop, as a pair of
      # intervals.
      def read_loops(path, cell_type:)
        CellType.require!(cell_type)
        File.readlines(path, chomp: true).filter_map.with_index(1) do |line, number|
          next if line.strip.empty? || line.start_with?("#", "track", "browser")

          fields = line.split(/\t|\s+/)
          raise FormatError, "#{path}:#{number}: BEDPE needs six columns" if fields.length < 6

          [Interval.new(chromosome: fields[0], start: Integer(fields[1]), stop: Integer(fields[2])),
           Interval.new(chromosome: fields[3], start: Integer(fields[4]), stop: Integer(fields[5]))]
        end
      end

      # :call-seq:
      #   Architecture.orientation(first, second) -> symbol
      #
      # Whether two CTCF sites are convergent, divergent or tandem, by the
      # strands of their motifs and their order along the chromosome.
      def orientation(first, second)
        left, right = [first, second].sort_by(&:start)
        return :convergent if left.strand == "+" && right.strand == "-"
        return :divergent if left.strand == "-" && right.strand == "+"

        :tandem
      end

      # :call-seq:
      #   Architecture.pair(first, second) -> Evidence::Claim
      #
      # What a pair of CTCF sites does, as a claim carrying its evidence level.
      # The extrusion explanation is marked +inferred+ and the convergence rule
      # +replicated+, because they are not equally well founded.
      def pair(first, second)
        kind = orientation(first, second)
        Evidence.claim("#{kind} CTCF pair: #{ORIENTATIONS[kind]}",
                       kind == :tandem ? :published_once : :replicated,
                       source: "Rao et al. 2014, Cell 159:1665")
      end

      # :call-seq:
      #   Architecture.relate(domains:, loops:, first:, second:, cell_type:) -> relation
      #
      # Whether two positions, given as <tt>[chromosome, position]</tt>, sit in
      # one contact domain in this biosample, how many boundaries lie between
      # them and how many called loops link them. A boundary between them is
      # reported with BOUNDARY_WARNING, since that is the case where an edit
      # has an effect the linear annotation does not show.
      def relate(domains:, first:, second:, cell_type:, loops: [])
        cell = CellType.agree!(domains.cell_type, cell_type)
        shared = domains.at(*first) & domains.at(*second)
        between = boundaries_between(domains, first, second)
        linking = loops.count { |(left, right)| links?(left, right, first, second) }
        Relation.new(cell_type: cell, from: locus(first), to: locus(second),
                     same_domain: !shared.empty?, boundaries: between.length, loops: linking,
                     claims: relation_claims(domains, shared, between, linking, cell))
      end

      # The claims a relation carries: the domain, the boundaries and the
      # loops, each with where it came from.
      def relation_claims(domains, shared, between, linking, cell)
        claims = []
        claims << if shared.empty?
                    domains.claim("the two positions are not in one called contact domain")
                  else
                    domains.claim("both positions lie in #{shared.first.locus}, one contact domain")
                  end
        unless between.empty?
          claims << Evidence.claim("#{between.length} domain boundary between them. #{BOUNDARY_WARNING}",
                                   :replicated, biosample: cell.label)
        end
        claims << domains.claim("#{linking} called loop(s) link the two positions") if linking.positive?
        claims
      end

      # The domain edges that fall between two positions on one chromosome.
      def boundaries_between(domains, first, second)
        return [] unless first[0] == second[0]

        low, high = [first[1], second[1]].minmax
        domains.intervals.select do |domain|
          domain.chromosome == first[0] &&
            ((domain.start > low && domain.start < high) || (domain.stop > low && domain.stop < high))
        end
      end

      # Whether a loop's two anchors cover the two positions, in either order.
      def links?(left, right, first, second)
        (left.covers?(*first) && right.covers?(*second)) ||
          (left.covers?(*second) && right.covers?(*first))
      end

      # A <tt>[chromosome, position]</tt> pair as a person reads it.
      def locus(position) = "#{position[0]}:#{position[1] + 1}"
    end
  end
end
