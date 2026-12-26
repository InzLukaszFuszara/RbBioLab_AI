# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require_relative "guide"

module RbBioLab
  module Design
    # On-target and off-target scoring.
    #
    # The v0.1 models are **transparent heuristics**, not the published models.
    # They rank candidates sensibly and are deterministic, which is what the
    # workflow and the tests need now. Rule Set 2/3, DeepSpCas9 and the published
    # CFD matrix arrive through the scoring plug-in API in v0.4 (see
    # ROADMAP.md §v0.4); until then every score carries #model_version so no
    # report can claim a published score it did not compute.
    module Scoring
      # Identifier written into every report next to a score.
      MODEL_VERSION = "rbbiolab-heuristic-0.1"

      # GC fraction that scores best; activity drops away from it in both
      # directions (Doench et al. 2014; Wang et al. 2014).
      OPTIMAL_GC = 0.55

      # Position weights for the mismatch penalty, from the PAM-proximal base
      # (index 0 of the reversed spacer) outwards. A mismatch next to the PAM
      # nearly abolishes cleavage; a mismatch at the distal end is tolerated.
      SEED_WEIGHTS = [
        0.95, 0.92, 0.90, 0.87, 0.83, 0.78, 0.72, 0.66, 0.60, 0.54,
        0.48, 0.42, 0.35, 0.30, 0.25, 0.20, 0.16, 0.12, 0.09, 0.06,
        0.05, 0.04, 0.03
      ].freeze

      # Extra penalty factor for transversions, which disrupt the duplex more
      # than transitions do.
      TRANSVERSION_FACTOR = 1.25

      # Purine/pyrimidine classes used to tell a transition from a transversion.
      PURINES = %w[A G].freeze

      module_function

      # :call-seq:
      #   Scoring.on_target(guide) -> float
      #
      # Heuristic on-target activity between 0.0 and 1.0. The composite is:
      #
      # * GC term — a triangular penalty around OPTIMAL_GC; guides below 0.30 or
      #   above 0.80 GC are heavily penalised.
      # * Homopolymer term — a run of four or more identical bases is penalised.
      # * Pol III terminator — +TTTT+ in the spacer is penalised hard, because a
      #   U6-driven guide is truncated at it.
      # * Transcription start — a spacer that does not begin with G is penalised
      #   slightly, because U6 transcription starts best on a G.
      #
      # The value is a ranking signal, not a predicted editing efficiency.
      def on_target(guide)
        spacer = guide.spacer
        score = 1.0
        score *= gc_term(spacer.gc_content)
        score *= homopolymer_term(spacer.longest_homopolymer)
        score *= 0.35 if guide.poly_t?
        score *= 0.95 unless guide.u6_friendly?
        clamp(score)
      end

      # The GC component of #on_target, exposed so the GUI can explain a score.
      def gc_term(gc_content)
        distance = (gc_content - OPTIMAL_GC).abs
        return 0.25 if gc_content < 0.30 || gc_content > 0.80

        clamp(1.0 - (distance * 1.4))
      end

      # The homopolymer component of #on_target.
      def homopolymer_term(longest_run)
        return 1.0 if longest_run < 4

        clamp(1.0 - ((longest_run - 3) * 0.18))
      end

      # :call-seq:
      #   Scoring.cfd(guide, offtarget_spacer, offtarget_pam: nil) -> float
      #
      # CFD-style cutting-frequency estimate for a candidate off-target site,
      # between 0.0 (no cleavage expected) and 1.0 (as good as the on-target).
      #
      # Each mismatch multiplies the score by <tt>1 - weight</tt>, where the
      # weight comes from SEED_WEIGHTS at that position counted from the
      # PAM-proximal end, scaled by TRANSVERSION_FACTOR for a transversion. When
      # +offtarget_pam+ is given and it does not satisfy the nuclease's PAM
      # grammar, the score is multiplied by 0.05, because a non-canonical PAM
      # still cleaves at a low rate.
      #
      # This is an approximation of Doench et al. 2016; the published matrix
      # replaces it in v0.4.
      def cfd(guide, offtarget_spacer, offtarget_pam: nil)
        on = guide.spacer.to_s
        off = offtarget_spacer.to_s
        raise SequenceError, "spacer lengths differ" unless on.length == off.length

        score = mismatch_product(on, off, guide.nuclease.pam_side)
        score *= 0.05 if offtarget_pam && !guide.nuclease.pam_matches?(offtarget_pam)
        clamp(score)
      end

      # :call-seq:
      #   Scoring.specificity(guide, offtargets) -> float
      #
      # Guide-level specificity in the style of Hsu et al. 2013:
      # <tt>1 / (1 + sum of the CFD scores of the off-targets)</tt>. A guide with
      # no off-target hit scores 1.0.
      def specificity(_guide, offtarget_scores)
        total = Array(offtarget_scores).sum.to_f
        1.0 / (1.0 + total)
      end

      # Product of the per-mismatch penalties of two equal-length spacers.
      def mismatch_product(guide_bases, site_bases, pam_side)
        product = 1.0
        guide_bases.each_char.with_index do |base, i|
          next if base == site_bases[i]

          distance = pam_side == :three_prime ? guide_bases.length - 1 - i : i
          weight = SEED_WEIGHTS[distance] || SEED_WEIGHTS.last
          weight *= TRANSVERSION_FACTOR if transversion?(base, site_bases[i])
          product *= clamp(1.0 - weight)
        end
        product
      end

      # True when the substitution swaps a purine for a pyrimidine or back.
      def transversion?(from, to)
        PURINES.include?(from) != PURINES.include?(to)
      end

      # Keeps a score inside 0.0..1.0.
      def clamp(value) = value.clamp(0.0, 1.0)
    end
  end
end
