# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require_relative "../errors"
require_relative "../evidence"
require_relative "architecture"
require_relative "cell_type"
require_relative "writers"

module RbBioLab
  module Epigenome
    # What else is inside the intervention: the genes a mark can reach from the
    # site it is written at, and the genes inside the contact domain a boundary
    # belongs to.
    #
    # Two of the designs in this version are not single-gene interventions
    # however they are described. A mark spreads from the binding site — EZH2
    # was reported to spread a couple of kilobases, which is far enough to
    # cover a neighbouring promoter. And a CTCF site or a TAD boundary is
    # shared by everything in the domain, so moving one is an intervention on
    # every gene in it.
    #
    # So this module answers with the list, and the list is produced
    # automatically rather than on request: a neighbour nobody asked about is
    # exactly the neighbour that gets missed.
    #
    #   RbBioLab::Epigenome::Neighbourhood.in_spread(:EZH2, start_sites,
    #                                                chromosome: "chr11",
    #                                                position: 17_741_000)
    #
    module Neighbourhood
      # Said wherever a boundary or a CTCF site is the target.
      BOUNDARY_IS_NOT_ONE_GENE =
        "A contact domain boundary is shared by everything inside the domain. Changing one is " \
        "not a single-gene intervention, whatever the design is called: the genes listed here " \
        "are inside the same domain and each of them can change. Measure them, and expect the " \
        "effect to be a redistribution of contacts rather than an on or off switch."

      # Said wherever a mark's spread is reported.
      SPREAD_IS_AN_ESTIMATE =
        "The distance a mark spreads is taken from what each system was reported to cover, " \
        "which was measured at a handful of loci. Treat the list of neighbours as the genes to " \
        "measure, not as a prediction of which will change."

      # One neighbouring gene, and why it is in the list.
      Neighbour = Struct.new(:gene, :locus, :distance, :reason, keyword_init: true) do
        # Hash form for reports, the command line and the windows.
        def to_h = { gene: gene, locus: locus, distance: distance, reason: reason }

        # The neighbour as one line.
        def to_s = "#{gene} at #{locus}, #{distance} nt away — #{reason}"
      end

      module_function

      # :call-seq:
      #   Neighbourhood.in_spread(writer, start_sites, chromosome:, position:) -> array
      #
      # Every gene whose start site falls inside the distance the writer's mark
      # was reported to reach from +position+, nearest first.
      def in_spread(writer, start_sites, chromosome:, position:)
        found = writer.is_a?(Writers::Writer) ? writer : Writers[writer]
        reach = Writers.spread_around(found, position)
        Array(start_sites).select { |site| site.chromosome == chromosome && reach.cover?(site.position) }
                          .map do |site|
          Neighbour.new(gene: site.gene, locus: site.locus,
                        distance: (site.position - position).abs,
                        reason: "within the #{found.spread} nt the #{found.mark} of " \
                                "#{found.name} was reported to cover")
        end.sort_by(&:distance)
      end

      # :call-seq:
      #   Neighbourhood.in_domain(domains, start_sites, chromosome:, position:) -> array
      #
      # Every gene inside the contact domain the position sits in. An empty
      # list means the domain file covers no gene there, not that the target is
      # alone in its domain.
      def in_domain(domains, start_sites, chromosome:, position:)
        domain = domain_at(domains, chromosome, position)
        return [] if domain.nil?

        Array(start_sites).select { |site| domain.covers?(chromosome, site.position) }
                          .map do |site|
          Neighbour.new(gene: site.gene, locus: site.locus,
                        distance: (site.position - position).abs,
                        reason: "inside the contact domain #{domain.locus}")
        end.sort_by(&:distance)
      end

      # The domain a position falls in, or nil.
      def domain_at(domains, chromosome, position)
        Array(domains).flat_map { |track| track.respond_to?(:intervals) ? track.intervals : track }
                      .find { |interval| interval.covers?(chromosome, position) }
      end

      # :call-seq:
      #   Neighbourhood.claims(neighbours, cell_type:, kind:) -> array of Evidence::Claim
      #
      # What can be said about a neighbour list, with its level. The list is
      # inferred — it comes from an annotation and a reported distance, not
      # from a measurement in the user's cells.
      def claims(neighbours, cell_type:, kind: :spread)
        source = kind == :domain ? "contact domains the user supplied" : "reported spread of the mark"
        [Evidence.claim("#{Array(neighbours).length} gene(s) inside the intervention besides " \
                        "the target: #{Array(neighbours).map(&:gene).uniq.join(", ")}",
                        :inferred, source: source, biosample: cell_type.to_s)]
      end

      # The sentences that go with a neighbour list of each kind.
      def notes(kind)
        kind == :domain ? [BOUNDARY_IS_NOT_ONE_GENE] : [SPREAD_IS_AN_ESTIMATE]
      end
    end
  end
end
