# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require_relative "../errors"
require_relative "../translate"

module RbBioLab
  module Translate
    # The safety studies a first dose rests on, and what each one is for.
    #
    #   plan = RbBioLab::Translate::Toxicology.plan(delivery: :lentivirus, cells: :hspc)
    #   plan.studies.map(&:name)
    #   plan.warnings
    #
    # Which studies are needed is not a fixed list: it follows from how the
    # editor is delivered and where the edited cells end up. An integrating
    # vector in cells that renew themselves needs an insertional-mutagenesis
    # study that a ribonucleoprotein in a post-mitotic tissue does not. A
    # product made from a cell line needs a tumorigenicity study because of
    # what it is made from, not because of what it does.
    #
    # The module names the studies and what each is evidence for. It does not
    # design them, and it does not say when enough has been done — that is the
    # regulator's answer and a toxicologist's work.
    module Toxicology
      # One study.
      Study = Struct.new(:name, :label, :question, :standard, :when_needed, :note,
                         keyword_init: true)

      # The studies, by name.
      STUDIES = {
        general_toxicity: {
          label: "General toxicity in a relevant species",
          question: "what the product does to an animal at and above the intended dose",
          standard: "OECD GLP; 21 CFR Part 58 in the United States",
          when_needed: "always, before a first dose in a person",
          note: "Relevance is the whole argument: a species the product does not work " \
                "in measures the vehicle, not the therapy."
        },
        tumorigenicity: {
          label: "Tumorigenicity",
          question: "whether the edited or manufactured cells form tumours",
          standard: "in vivo study in immunodeficient animals, with a soft-agar assay " \
                    "as a screen",
          when_needed: "where cells are expanded in culture, immortalised, or derived " \
                       "from pluripotent stem cells",
          note: "The question is about the cells as made, which is why it belongs to " \
                "manufacturing as much as to biology."
        },
        insertional_mutagenesis: {
          label: "Insertional mutagenesis and clonality",
          question: "whether an integrated vector drives a clone",
          standard: "insertion-site sequencing with clonal-abundance analysis",
          when_needed: "where the vector integrates, above all in self-renewing cells",
          note: "The clinical history that made this standard is the reason the " \
                "follow-up runs for years."
        },
        off_target_in_vivo: {
          label: "Off-target editing in the treated tissue",
          question: "where else the nuclease cut, in the tissue that was dosed",
          standard: "a measured assay — GUIDE-seq, CIRCLE-seq, DISCOVER-seq — with " \
                    "targeted sequencing of the candidate sites",
          when_needed: "always; prediction alone is not evidence",
          note: "A site that no algorithm predicted is the one this study exists to find."
        },
        structural_variants: {
          label: "Large deletions, translocations and chromosome loss",
          question: "what the cut did beyond a small indel",
          standard: "long-read or targeted structural sequencing; karyotype where " \
                    "cells are expanded",
          when_needed: "always for a double-strand break; especially with two guides",
          note: "Short-read amplicon sequencing cannot see these events, which is why " \
                "a clean amplicon result is not an answer to this question."
        },
        immunogenicity: {
          label: "Immunogenicity of the editor and the vector",
          question: "what the immune system does to the product, and to the cells " \
                    "that carry it",
          standard: "antibody and T-cell assays; pre-existing immunity screening",
          when_needed: "always for a protein or a capsid, and before a repeat dose",
          note: "Pre-existing antibodies decide who can be dosed at all, which makes " \
                "this a recruitment question as well as a safety one."
        },
        germline_transmission: {
          label: "Germline transmission",
          question: "whether the vector or editor reaches the gonads",
          standard: "tissue sampling in the animal study, gonads included",
          when_needed: "for any systemic administration",
          note: "This is a safety study, not an editing strategy. RbBioLab AI refuses " \
                "a germline design; this study exists to show that a somatic one " \
                "stayed somatic."
        }
      }.freeze

      # Deliveries that integrate, and therefore need the clonality study.
      INTEGRATING = %i[lentivirus retrovirus gammaretrovirus transposon integrase].freeze

      # Cell types that renew themselves, where a clone can expand.
      SELF_RENEWING = %i[hspc ipsc t_cell].freeze

      # A plan: the studies, and what the programme should know about them.
      Plan = Struct.new(:delivery, :cells, :studies, :warnings, :notes, keyword_init: true) do
        # True when the plan includes a study of clonal outgrowth.
        def clonality? = studies.any? { |study| study.name == :insertional_mutagenesis }
      end

      module_function

      # :call-seq:
      #   Toxicology.plan(delivery:, cells: nil, expanded: false, systemic: true) -> plan
      #
      # The studies this product needs, and why each is in the list.
      def plan(delivery:, cells: nil, expanded: false, systemic: true)
        delivery = delivery.to_s.downcase.to_sym
        cells = cells.to_s.downcase.to_sym unless cells.nil?
        names = %i[general_toxicity off_target_in_vivo structural_variants immunogenicity]
        names << :insertional_mutagenesis if INTEGRATING.include?(delivery)
        names << :tumorigenicity if expanded || SELF_RENEWING.include?(cells)
        names << :germline_transmission if systemic
        Plan.new(delivery: delivery, cells: cells, studies: names.map { |name| study(name) },
                 warnings: warnings_for(delivery, cells, systemic), notes: NOTES).freeze
      end

      # :call-seq:
      #   Toxicology.study(name) -> study
      #
      # One study by name. Raises Error for one it does not know.
      def study(name)
        key = name.to_s.to_sym
        entry = STUDIES[key] or raise Error, "unknown study #{name.inspect}"
        Study.new(name: key, **entry).freeze
      end

      # Said with every plan.
      NOTES = ["These are the studies, not their designs: a toxicologist writes those.",
               "RbBioLab AI does not say when enough has been done. The regulator does."].freeze

      # What this combination makes worse, in the sentences a reader needs.
      def warnings_for(delivery, cells, systemic)
        warnings = []
        if INTEGRATING.include?(delivery) && SELF_RENEWING.include?(cells)
          warnings << "an integrating vector in self-renewing cells is the combination " \
                      "the clonality requirement was written for: expect years of " \
                      "follow-up, not months"
        end
        if systemic
          warnings << "a systemic administration samples the gonads in the animal study, " \
                      "which is how a somatic programme shows that it stayed somatic"
        end
        warnings
      end
    end
  end
end
