# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require_relative "guide"
require_relative "../errors"

module RbBioLab
  module Design
    # Overlays the patient's own variants onto guide candidates.
    #
    # A guide is designed against the reference, but it has to anneal to the
    # patient's genome. A single nucleotide polymorphism in the PAM or in the
    # seed region is enough to make a perfectly scored candidate cut nothing,
    # and an indel under the protospacer does the same. This is one of the most
    # common reasons a design fails in the laboratory, so a candidate that a
    # variant invalidates is **reported as invalidated, never silently dropped**
    # — the user needs to see that the reference-based design was rejected for
    # their patient, and why.
    #
    #   overlay = RbBioLab::Design::VariantOverlay.new(variants, chromosome: "11")
    #   assessed = overlay.apply(guides)
    #   assessed.reject(&:usable?).map(&:reasons)
    #
    # Guide coordinates must be in the same coordinate system as the variants:
    # load the target sequence with its genomic offset (Ensembl#sequence_region
    # does this) or pass variants whose positions are relative to the sequence.
    module VariantOverlayStatus
      # Statuses an assessed candidate can carry, worst last.
      ORDER = %i[valid altered invalidated].freeze
    end

    # One candidate after the overlay.
    GuideAssessment = Struct.new(:guide, :status, :reasons, :variants, :allele_specific,
                                 keyword_init: true) do
      # True when the candidate can still be used as designed.
      def usable? = status != :invalidated

      # True when a variant changes the candidate without invalidating it.
      def altered? = status == :altered

      # True when the candidate was rejected for this patient.
      def invalidated? = status == :invalidated

      # True when a heterozygous variant makes allele-specific editing possible:
      # the guide matches one allele and not the other.
      def allele_specific? = !!allele_specific

      # Hash form for reports, the CLI and the GUI.
      def to_h
        {
          guide: guide.label, status: status, reasons: reasons,
          variants: variants.map { |v| v.respond_to?(:to_h) ? v.to_h : v },
          allele_specific: allele_specific?
        }
      end
    end

    # Applies a set of patient variants to guide candidates.
    class VariantOverlay
      # [Array] the variants considered.
      attr_reader :variants
      # [String, nil] the chromosome the guides sit on.
      attr_reader :chromosome

      # :call-seq:
      #   VariantOverlay.new(variants, chromosome: nil, sample: nil) -> overlay
      #
      # +variants+ is an IO::Vcf::Variants, an array of IO::Vcf::Variant, or any
      # object that answers +position+, +reference+ and +alternates+.
      # +chromosome+ restricts the overlay to one chromosome; +sample+ names the
      # sample whose genotype decides zygosity in a multi-sample VCF.
      def initialize(variants, chromosome: nil, sample: nil)
        @variants = variants.respond_to?(:records) ? variants.records : Array(variants)
        @chromosome = chromosome&.to_s&.sub(/\Achr/i, "")
        @sample = sample
      end

      # :call-seq:
      #   apply(guides) -> array of GuideAssessment
      #
      # Assesses every candidate against the variants, in the order given.
      def apply(guides)
        Array(guides).map { |guide| assess(guide) }
      end

      # :call-seq:
      #   assess(guide) -> GuideAssessment
      #
      # The assessment of one candidate: +:valid+ when no variant touches it,
      # +:altered+ when a variant changes a PAM-distal protospacer base, and
      # +:invalidated+ when a variant hits the PAM, the seed region, or changes
      # the length of the site.
      def assess(guide)
        hits = overlapping(guide)
        return GuideAssessment.new(guide: guide, status: :valid, reasons: [], variants: []) if hits.empty?

        reasons = []
        status = :valid
        allele_specific = false

        hits.each do |variant|
          verdict, reason = classify(guide, variant)
          status = worse_of(status, verdict)
          reasons << reason
          allele_specific = true if heterozygous?(variant)
        end

        GuideAssessment.new(guide: guide, status: status, reasons: reasons,
                            variants: hits, allele_specific: allele_specific)
      end

      # Variants that overlap the candidate's protospacer or PAM.
      def overlapping(guide)
        from = [guide.pam_range.first, guide.protospacer_range.first].min
        to = [guide.pam_range.last, guide.protospacer_range.last].max
        span = from...to

        @variants.select do |variant|
          next false if @chromosome && variant.respond_to?(:chrom) &&
                        variant.chrom.to_s.sub(/\Achr/i, "") != @chromosome

          variant.position < span.last && variant_stop(variant) > span.first
        end
      end

      private

      # The classification of one variant against one candidate.
      def classify(guide, variant)
        descriptor = describe(variant)

        if length_changing?(variant)
          [:invalidated, "#{descriptor} changes the length of the target site"]
        elsif overlaps?(variant, guide.pam_range)
          [:invalidated, "#{descriptor} falls in the PAM"]
        elsif overlaps?(variant, guide.seed_range)
          [:invalidated, "#{descriptor} falls in the seed region"]
        else
          [:altered, "#{descriptor} falls in the PAM-distal protospacer; " \
                     "expect reduced but not abolished activity"]
        end
      end

      # Whether a variant and a range overlap.
      def overlaps?(variant, range)
        variant.position < range.last && variant_stop(variant) > range.first
      end

      # 0-based half-open end of a variant's reference allele.
      def variant_stop(variant)
        variant.respond_to?(:stop) ? variant.stop : variant.position + variant.reference.length
      end

      # Whether any alternate allele changes the length of the site.
      def length_changing?(variant)
        Array(variant.alternates).any? { |allele| allele.length != variant.reference.length }
      end

      # Whether the patient carries the variant on one allele only.
      def heterozygous?(variant)
        return false unless variant.respond_to?(:zygosity)

        variant.zygosity(@sample) == :heterozygous
      end

      # A short description of a variant for a reason line.
      def describe(variant)
        name = variant.respond_to?(:id) && variant.id ? variant.id : "variant"
        position = variant.position + 1 # reported 1-based, as users read coordinates
        "#{name} at #{position} (#{variant.reference}>#{Array(variant.alternates).join(",")})"
      end

      # The worse of two statuses.
      def worse_of(left, right)
        order = VariantOverlayStatus::ORDER
        order[[order.index(left), order.index(right)].max]
      end
    end
  end
end
