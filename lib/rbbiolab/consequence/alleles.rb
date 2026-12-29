# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require_relative "../errors"
require_relative "../consequence"
require_relative "protein"
require_relative "truncation"

module RbBioLab
  module Consequence
    # The predicted repair products ranked by what they leave behind, beside
    # the ranking by how often they happen.
    #
    # Up to now a repair prediction answered "how often" and a design was chosen
    # on the frameshift probability. That ranking has a blind spot: the most
    # frequent frameshift allele may be the one that escapes decay and leaves a
    # dominant-negative, while a rarer allele gives a clean null. Both rankings
    # are shown, because they disagree and which one matters depends on what the
    # edit is for — and that is the user's judgement, not this application's.
    module Alleles
      # What an allele leaves behind, best first for a knockout.
      ORDER = %i[clean_null truncated in_frame unchanged].freeze

      # What each class is.
      CLASSES = {
        clean_null: "a frameshift whose premature stop triggers decay: no protein",
        truncated: "a frameshift whose stop escapes decay: a shortened protein is made",
        in_frame: "an in-frame change: a protein missing or gaining residues, often partly " \
                  "functional and sometimes a dominant-negative",
        unchanged: "no change to the coding sequence"
      }.freeze

      # Said on every answer.
      TWO_RANKINGS =
        "Two rankings are shown and they disagree. The frequency ranking says which allele you " \
        "will get most of; the consequence ranking says which allele you want. A design is " \
        "chosen on both: a rare clean null in a pool of truncating alleles is not a knockout, " \
        "and the alleles are not a population average — each cell carries one or two of them."

      # One allele, with what it costs.
      Allele = Struct.new(:label, :frequency, :length_change, :classification, :residues,
                          :decay, :reason, :truncation, keyword_init: true) do
        # Where this allele stands in the consequence ranking.
        def rank = ORDER.index(classification) || ORDER.length

        # Hash form for reports, +--json+ and the windows.
        def to_h
          { label: label, frequency: frequency&.round(4), length_change: length_change,
            classification: classification, meaning: CLASSES[classification],
            residues: residues, decay: decay, reason: reason,
            dominant_negative: truncation&.dominant_negative? }.compact
        end
      end

      module_function

      # The classes an allele can fall in, best first for a knockout.
      def classes = ORDER

      # :call-seq:
      #   Alleles.rank(prediction, cds:, cut_in_cds:, junctions: [], domains: []) -> Hash
      #
      # Every predicted repair product, with what it leaves behind.
      # +cut_in_cds+ is the cut site's position in the coding sequence, 1-based,
      # so that a deletion can be applied to the right place; +domains+ is the
      # protein's domain table, which is what makes a dominant-negative visible.
      def rank(prediction, cds:, cut_in_cds:, junctions: [], domains: [])
        text = cds.to_s.upcase.gsub(/[^ACGTN]/, "")
        raise ValidationError, "an allele ranking needs the coding sequence" if text.empty?

        alleles = Array(prediction.outcomes).map do |outcome|
          allele_for(outcome, text, cut_in_cds.to_i, junctions, domains)
        end
        { by_frequency: alleles.map(&:to_h),
          by_consequence: alleles.sort_by { |allele| [allele.rank, -allele.frequency.to_f] }
                                 .map(&:to_h),
          notes: notes_for(alleles) }
      end

      # One repair product, applied to the coding sequence and assessed.
      def allele_for(outcome, text, cut_in_cds, junctions, domains)
        edited = apply(outcome, text, cut_in_cds)
        assessed = Protein.assess(edited, label: outcome.label, junctions: junctions)
        truncation = unless domains.empty? || assessed.decayed?
                       Truncation.assess(assessed.residues, domains: domains)
                     end
        Allele.new(label: outcome.label, frequency: outcome.frequency,
                   length_change: outcome.length_change, residues: assessed.residues,
                   decay: assessed.decay, reason: assessed.reason, truncation: truncation,
                   classification: classify(outcome, assessed))
      end

      # The coding sequence with one repair product applied.
      def apply(outcome, text, cut_in_cds)
        index = [cut_in_cds - 1, 0].max
        bases = text.dup
        if outcome.kind == :insertion
          bases.insert(index, outcome.insertion.to_s)
        else
          bases.slice!(index, outcome.deletion.to_i)
        end
        bases
      end

      # Which class an allele falls in.
      def classify(outcome, assessed)
        return :unchanged if outcome.length_change.zero?
        return :in_frame unless outcome.frameshift?

        assessed.decayed? ? :clean_null : :truncated
      end

      # What the designer has to be told.
      def notes_for(alleles)
        notes = [TWO_RANKINGS]
        best = alleles.min_by(&:rank)
        most = alleles.max_by { |allele| allele.frequency.to_f }
        if best && most && best.label != most.label
          notes << "The most frequent allele (#{most.label}) is not the one that leaves the " \
                   "cleanest result (#{best.label}): #{CLASSES[most.classification]} against " \
                   "#{CLASSES[best.classification]}."
        end
        poisoning = alleles.select { |allele| allele.truncation&.dominant_negative? }
        unless poisoning.empty?
          notes << "#{poisoning.length} allele(s) leave a product that keeps its binding or " \
                   "oligomerisation domain with the catalytic domain gone: " \
                   "#{poisoning.map(&:label).join(", ")}. That is the arrangement a " \
                   "dominant-negative needs."
        end
        notes
      end

      private_class_method :apply, :classify, :notes_for, :allele_for
    end
  end
end
