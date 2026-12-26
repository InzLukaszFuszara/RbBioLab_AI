# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require_relative "guide"
require_relative "../errors"

module RbBioLab
  module Design
    # On-target and off-target scoring.
    #
    # The models shipped here are **transparent heuristics**, not the published
    # models: RbBioLab cannot redistribute the Rule Set 2 coefficients, the
    # DeepSpCas9 weights or the Doench CFD matrix, and it does not pretend to
    # have reimplemented them. Every score therefore carries a model version, so
    # no report can claim a published score it did not compute.
    #
    # From v0.4 a scoring model is a **plug-in**: anything that answers +call+
    # with a guide and returns a number between 0 and 1 can be registered and
    # then named wherever a score is asked for. That is how a licensed or
    # locally trained model — Rule Set 2, Rule Set 3, DeepSpCas9 — is used
    # without this project shipping its weights.
    #
    #   RbBioLab::Design::Scoring::Models.register(:rule_set_2, version: "azimuth-2.0") do |guide|
    #     MyAzimuth.predict(guide.spacer.to_s)
    #   end
    #   RbBioLab::Design::Scoring.on_target(guide, model: :rule_set_2)
    #
    # The published CFD matrix is supplied the same way, as a Hash passed to
    # .cfd, rather than being built in.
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

      # The registry of on-target scoring models.
      #
      # A model is a callable taking a Guide and returning a number between 0
      # and 1, registered under a name with the version string that goes into
      # every report beside its scores.
      module Models
        # A registered model: what to call, and what to call it in a report.
        Entry = Struct.new(:name, :version, :description, :callable, keyword_init: true) do
          # Scores one guide, and checks that the model behaved.
          def score(guide)
            value = callable.call(guide)
            Float(value).clamp(0.0, 1.0)
          rescue TypeError, ArgumentError => e
            raise Error, "scoring model #{name} returned #{value.inspect}: #{e.message}"
          end

          # Hash form for reports.
          def to_h = { name: name, version: version, description: description }
        end

        @registry = {}

        class << self
          # :call-seq:
          #   Models.register(name, version:, description: nil) { |guide| ... } -> Entry
          #
          # Registers a scoring model, replacing one of the same name. The block
          # — or a +callable:+ answering +call+ — receives a Guide and returns a
          # number between 0 and 1.
          def register(name, version:, description: nil, callable: nil, &block)
            body = callable || block or
              raise ArgumentError, "give a block or callable: for scoring model #{name}"

            @registry[name.to_sym] = Entry.new(name: name.to_sym, version: version,
                                               description: description, callable: body)
          end

          # :call-seq:
          #   Models[name] -> Entry
          #
          # Looks up a registered model. Raises UnknownComponentError otherwise.
          def [](name)
            @registry.fetch(name.to_sym) do
              raise UnknownComponentError,
                    "unknown scoring model #{name.inspect}; known: #{names.join(", ")}"
            end
          end

          # Names of the registered models.
          def names = @registry.keys

          # Every registered model.
          def all = @registry.values

          # True when a model of that name is registered.
          def registered?(name) = @registry.key?(name.to_sym)

          # Removes a registered model; the built-ins cannot be removed.
          def unregister(name)
            raise Error, "#{name} is a built-in model" if BUILT_IN.include?(name.to_sym)

            @registry.delete(name.to_sym)
          end
        end
      end

      # Models that ship with RbBioLab and cannot be unregistered.
      BUILT_IN = %i[heuristic position_weighted].freeze

      # Positional base preferences, as a fraction added to or taken from the
      # score. They follow the direction of the published preferences — a G
      # beside the PAM helps, a T there hurts — without claiming their
      # coefficients.
      POSITION_PREFERENCES = {
        -1 => { "G" => 0.06, "T" => -0.06 },
        -2 => { "G" => 0.04, "C" => 0.02, "T" => -0.04 },
        -3 => { "A" => -0.02, "G" => 0.02 },
        0 => { "G" => 0.03, "T" => -0.03 }
      }.freeze

      module_function

      # :call-seq:
      #   Scoring.on_target(guide, model: :heuristic) -> float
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
      # +model+ names a registered model (see Models) when something better
      # than the built-in heuristic is installed.
      def on_target(guide, model: nil)
        return Models[model].score(guide) if model

        heuristic(guide)
      end

      # The built-in heuristic, which is what .on_target uses by default.
      def heuristic(guide)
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
      #   Scoring.position_weighted(guide) -> float
      #
      # The heuristic with positional base preferences applied: the same shape
      # of answer, tilted by which base sits where in the protospacer. It is
      # offered as a second opinion, not as a published model.
      def position_weighted(guide)
        spacer = guide.spacer.to_s
        # A negative key counts from the PAM-proximal end, which is where the
        # published preferences are strongest; Ruby indexes that way already.
        adjustment = POSITION_PREFERENCES.sum do |offset, preferences|
          preferences.fetch(spacer[offset].to_s, 0.0)
        end
        clamp(heuristic(guide) + adjustment)
      end

      # :call-seq:
      #   Scoring.cfd(guide, offtarget_spacer, offtarget_pam: nil, matrix: nil) -> float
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
      # This is an approximation of Doench et al. 2016. Pass the published
      # matrix as +matrix+ — a Hash keyed by <tt>[position, guide_base,
      # site_base]</tt> with the measured factor — to use it instead; RbBioLab
      # does not redistribute it.
      def cfd(guide, offtarget_spacer, offtarget_pam: nil, matrix: nil)
        on = guide.spacer.to_s
        off = offtarget_spacer.to_s
        raise SequenceError, "spacer lengths differ" unless on.length == off.length

        score = if matrix
                  matrix_product(on, off, matrix)
                else
                  mismatch_product(on, off, guide.nuclease.pam_side)
                end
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

      # Product of the factors a supplied CFD matrix gives for each mismatch.
      # A pair the matrix does not mention is taken as fully tolerated, which is
      # how the published matrix is used: it lists what was measured.
      def matrix_product(guide_bases, site_bases, matrix)
        product = 1.0
        guide_bases.each_char.with_index do |base, i|
          next if base == site_bases[i]

          product *= Float(matrix.fetch([i, base, site_bases[i]], 1.0))
        end
        clamp(product)
      end

      # True when the substitution swaps a purine for a pyrimidine or back.
      def transversion?(from, to)
        PURINES.include?(from) != PURINES.include?(to)
      end

      # Keeps a score inside 0.0..1.0.
      def clamp(value) = value.clamp(0.0, 1.0)

      Models.register(:heuristic, version: MODEL_VERSION,
                                  description: "GC, homopolymer and Pol III heuristic.",
                                  callable: ->(guide) { heuristic(guide) })

      Models.register(:position_weighted, version: "rbbiolab-position-weighted-0.1",
                                          description: "The heuristic tilted by base preferences.",
                                          callable: ->(guide) { position_weighted(guide) })
    end
  end
end
