# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require_relative "../errors"
require_relative "../evidence"
require_relative "../design/off_target"
require_relative "cell_type"

module RbBioLab
  module Epigenome
    # Where a nuclease-dead Cas protein **binds**, which is not the same
    # question as where a nuclease **cuts**.
    #
    # A cut needs the R-loop to be complete enough for the nuclease domains to
    # fire; binding does not. dCas9 occupies hundreds to thousands of
    # partially complementary sites across a genome, most of them matching only
    # the PAM-proximal part of the spacer, and at every one of them it brings
    # the effector it is fused to. So a CRISPRi or CRISPRa design has an
    # off-target question of its own, and the nuclease off-target score is the
    # wrong model for it: it is tuned to the tolerance for cleavage, which is
    # narrower, and using it here understates the number of sites by an order
    # of magnitude.
    #
    #   sites = RbBioLab::Epigenome::Binding.sites(guide, reference,
    #                                              cell_type: :k562)
    #   sites.first.seed_matched?   # => true
    #   RbBioLab::Epigenome::Binding.caution(sites)
    #
    # What this module will not do: it will not report a count as the number of
    # sites that will be bound in the user's cells. Occupancy depends on
    # chromatin, on how much dCas9 is present and on the cell type, and the
    # claims here say so and carry their evidence level.
    module Binding
      # The PAM-proximal bases that decide whether dCas9 stays. ChIP-seq of
      # dCas9 finds its off-target sites concentrated at loci matching this
      # much of the spacer and little else.
      SEED = 10

      # How many mismatches outside the seed this model still counts as a
      # binding site. Cleavage is usually scanned at three or four; binding is
      # tolerant well past that, which is the whole point of the module.
      TOLERANCE = 8

      # Said on every answer this module gives.
      NOT_THE_NUCLEASE_MODEL =
        "These are binding sites, not cut sites. dCas9 occupies partially complementary loci " \
        "without cleaving them and brings its effector to each one, and it tolerates more " \
        "mismatches for binding than a nuclease does for cutting. A specificity score from " \
        "the nuclease designer is the wrong model here and would understate this question."

      # Said wherever a count appears.
      COUNT_IS_NOT_OCCUPANCY =
        "A count of candidate sites is not a measurement of occupancy. How many are actually " \
        "bound in your cells depends on the chromatin at each one and on how much dCas9 is " \
        "present. Measure it with ChIP-seq or CUT&RUN in the cells you will use; this list " \
        "says where to look, not what will happen."

      # Said wherever an effector would act at a site.
      EFFECTOR_TRAVELS =
        "Wherever dCas9 lands, the effector lands with it. A repressor at an off-target " \
        "promoter represses that gene, and an activator at one activates it; neither leaves " \
        "an indel behind to find afterwards, which is why this is measured by expression or " \
        "by occupancy rather than by sequencing the locus."

      # One site dCas9 is expected to bind.
      Site = Struct.new(:chromosome, :position, :strand, :mismatches, :seed_mismatches,
                        :protospacer, :pam, :near_promoter, keyword_init: true) do
        # True when the PAM-proximal seed matches, which is where dCas9's
        # off-target occupancy concentrates.
        def seed_matched? = seed_mismatches.zero?

        # True when the site sits close enough to a start site for an effector
        # to act on that gene.
        def near_promoter? = !!near_promoter

        # The site as a person reads it: 1-based.
        def locus = "#{chromosome}:#{position + 1}"

        # Hash form for reports, the command line and the windows.
        def to_h
          { chromosome: chromosome, position: position, strand: strand,
            mismatches: mismatches, seed_mismatches: seed_mismatches,
            protospacer: protospacer, pam: pam, seed_matched: seed_matched?,
            near_promoter: near_promoter? }
        end
      end

      module_function

      # :call-seq:
      #   Binding.sites(guide, reference, cell_type:, tolerance: TOLERANCE,
      #                 start_sites: []) -> array of Site
      #
      # Candidate binding sites in +reference+, seed-matched first. With
      # +start_sites+ given — a list of Promoter::Site — each site is marked
      # when it falls near one, because an effector at an off-target promoter
      # acts on that gene and that is the consequence worth looking at first.
      def sites(guide, reference, cell_type:, tolerance: TOLERANCE, start_sites: [], window: 1_000)
        CellType.require!(cell_type)
        hits = Design::OffTarget.scan(guide, reference, max_mismatches: tolerance)
        found = hits.reject(&:on_target?).map do |hit|
          build(guide, hit, start_sites, window)
        end
        found.sort_by { |site| [site.seed_mismatches, site.mismatches] }
      end

      # :call-seq:
      #   Binding.seed_matched(sites) -> array of Site
      #
      # The sites whose PAM-proximal seed matches, which is the subset worth
      # measuring first.
      def seed_matched(sites) = Array(sites).select(&:seed_matched?)

      # The sites that sit near a start site, where the effector acts on a gene.
      def at_promoters(sites) = Array(sites).select(&:near_promoter?)

      # :call-seq:
      #   Binding.claims(sites, cell_type:) -> array of Evidence::Claim
      #
      # What can honestly be said about a list of binding sites, each claim
      # with its level. The model itself is inferred — it is a mismatch rule,
      # not a measurement — and the literature behind the rule is cited.
      def claims(sites, cell_type:)
        [Evidence.claim("#{Array(sites).length} candidate binding site(s), " \
                        "#{seed_matched(sites).length} with the PAM-proximal #{SEED} bases " \
                        "matched", :inferred,
                        source: "mismatch model of this project; weights in Binding::SEED",
                        biosample: cell_type.to_s),
         Evidence.claim("dCas9 binds many partially matched loci genome-wide without cutting " \
                        "them, with occupancy concentrated at sites matching the PAM-proximal " \
                        "part of the spacer", :replicated,
                        source: "Kuscu et al. 2014, Nat Biotechnol 32:677; " \
                                "Wu et al. 2014, Nat Biotechnol 32:670"),
         Evidence.claim("most dCas9 binding events produce no measurable change in " \
                        "transcription on their own, so a site list is a place to look rather " \
                        "than a list of effects", :published_once,
                        source: "O'Geen et al. 2015, Nucleic Acids Res 43:3389")]
      end

      # What to do about a list of sites, in words. This is deliberately not a
      # score: a single number here would be read as the nuclease specificity
      # score, which is the model this module exists to replace.
      def caution(sites, effector: nil)
        notes = [NOT_THE_NUCLEASE_MODEL, COUNT_IS_NOT_OCCUPANCY, EFFECTOR_TRAVELS]
        promoters = at_promoters(sites)
        unless promoters.empty?
          notes << "#{promoters.length} candidate site(s) sit near an annotated start site: " \
                   "#{promoters.first(5).map(&:locus).join(", ")}. Measure those genes as well " \
                   "as the target#{" when using #{effector}" if effector}."
        end
        notes << "Compare a non-targeting guide and a second guide against the same gene: a " \
                 "change both guides share is the target's, and a change only one produces is " \
                 "that guide's own."
        notes
      end

      # One site from one off-target hit.
      def build(guide, hit, start_sites, window)
        seed = seed_mismatches(guide, hit)
        position = hit.position
        Site.new(chromosome: guide.reference_id || "reference", position: position,
                 strand: hit.strand, mismatches: hit.mismatches, seed_mismatches: seed,
                 protospacer: hit.protospacer.to_s, pam: hit.pam.to_s,
                 near_promoter: Array(start_sites).any? do |site|
                   (site.position - position).abs <= window
                 end)
      end

      # Mismatches inside the PAM-proximal seed, which is where they matter for
      # binding. The positions are counted from the PAM end, as the literature
      # counts them.
      def seed_mismatches(guide, hit)
        positions = hit.mismatch_positions(guide)
        length = guide.spacer.to_s.length
        positions.count { |position| position > length - SEED }
      end

      private_class_method :build, :seed_mismatches
    end
  end
end
