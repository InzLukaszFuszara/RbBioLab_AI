# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require_relative "../errors"
require_relative "../delivery"

module RbBioLab
  module Delivery
    # Integrating vectors: where they insert, and what that risks.
    #
    #   risk = RbBioLab::Delivery::Integrating.assess(:lentivirus, cell_type: :hspc)
    #   risk.level           # => :moderate
    #   risk.monitoring      # what has to be measured afterwards
    #
    # A vector that integrates leaves the patient with a mutation RbBioLab AI
    # cannot take back, so this module reports the insertion-site preference of
    # each vector, the clinical history behind it, and the monitoring that
    # history made standard. The figures are from gene-therapy trials and from
    # insertion-site studies, each named.
    module Integrating
      # A vector that inserts into the genome.
      Vector = Struct.new(:name, :label, :preference, :level, :history, :reference, :note,
                          keyword_init: true)

      # What a risk assessment comes to.
      Assessment = Struct.new(:vector, :cell_type, :level, :notes, :monitoring, :warnings,
                              keyword_init: true) do
        # True when a non-integrating alternative should be considered first.
        def prefer_alternative? = level == :high
      end

      # The vectors RbBioLab AI assesses.
      VECTORS = {
        lentivirus: Vector.new(
          name: :lentivirus, label: "Self-inactivating lentivirus",
          preference: "the bodies of actively transcribed genes, away from promoters",
          level: :moderate,
          history: "No leukaemia has been reported from a self-inactivating lentiviral " \
                   "trial, but clonal expansion has been seen and followed.",
          reference: "Cattoglio et al. 2007, Blood 110:1770; Biffi et al. 2013, Science 341:1233158",
          note: "Integrating into gene bodies rather than promoters is what makes it " \
                "safer than a gammaretrovirus, not a lack of integration."
        ),
        gammaretrovirus: Vector.new(
          name: :gammaretrovirus, label: "Gammaretrovirus",
          preference: "transcription start sites and enhancers, which is the dangerous place",
          level: :high,
          history: "Insertional activation of LMO2 caused leukaemia in the X-SCID trials.",
          reference: "Hacein-Bey-Abina et al. 2003, Science 302:415",
          note: "Only used now with a self-inactivating long terminal repeat, and " \
                "generally not at all where a lentivirus will do."
        ),
        transposon: Vector.new(
          name: :transposon, label: "Sleeping Beauty or piggyBac transposon",
          preference: "close to random for Sleeping Beauty; piggyBac prefers TTAA near genes",
          level: :moderate,
          history: "In clinical use for CAR-T; piggyBac integrations have been found " \
                   "in a lymphoma that arose after treatment.",
          reference: "Bishop et al. 2021, N Engl J Med 384:1410",
          note: "Cheaper than a virus and carries more, but the transposase can " \
                "remobilise the cargo if it is still present."
        ),
        integrase: Vector.new(
          name: :integrase, label: "Serine integrase at a landing site",
          preference: "one chosen landing site, with pseudo-sites elsewhere",
          level: :low,
          history: "Not yet in a registered trial; the pseudo-site profile is what " \
                   "decides its safety.",
          reference: "Durrant et al. 2023, Nat Biotechnol 41:488",
          note: "The only integrating route whose site is chosen rather than " \
                "sampled, which is why RbBioLab AI reports its pseudo-sites."
        )
      }.freeze

      # Cell types where an integration matters more, because the cell
      # self-renews and a clone can expand for the patient's lifetime.
      LONG_LIVED = %i[hspc t_cell ipsc].freeze

      # What has to be measured after an integrating vector, whatever the
      # vector is.
      BASELINE_MONITORING = [
        "vector copy number per cell, which predicts both efficacy and risk",
        "an insertion-site profile by linear amplification-mediated PCR or similar",
        "clonal abundance over time, to catch an expanding clone early"
      ].freeze

      module_function

      # :call-seq:
      #   assess(vector, cell_type:, copy_number: nil) -> assessment
      #
      # What integrating this vector into these cells risks, and what has to be
      # watched afterwards.
      def assess(vector, cell_type:, copy_number: nil)
        entry = self[vector]
        level = level_for(entry, cell_type)
        Assessment.new(vector: entry, cell_type: cell_type.to_sym, level: level,
                       notes: notes_for(entry), monitoring: monitoring_for(entry, cell_type),
                       warnings: warnings_for(entry, cell_type, level, copy_number))
      end

      # A vector by name.
      def [](name)
        VECTORS.fetch(name.to_sym) do
          raise UnknownComponentError, "unknown integrating vector #{name.inspect}"
        end
      end

      # The risk level, raised a step in a cell type that self-renews.
      def level_for(vector, cell_type)
        return vector.level unless LONG_LIVED.include?(cell_type.to_sym)

        { low: :moderate, moderate: :high, high: :high }.fetch(vector.level)
      end

      # The sentences behind the assessment.
      def notes_for(vector)
        ["#{vector.label} integrates into #{vector.preference}.", vector.note,
         vector.history, "Reference: #{vector.reference}."]
      end

      # What has to be measured afterwards.
      def monitoring_for(vector, cell_type)
        list = BASELINE_MONITORING.dup
        if LONG_LIVED.include?(cell_type.to_sym)
          list << "long-term follow-up, which regulators ask for over 15 years after an " \
                  "integrating vector in a self-renewing cell"
        end
        list << "pseudo-site occupancy at the sites the design predicted" if
          vector.name == :integrase
        list
      end

      # What the assessment wants a person to decide.
      def warnings_for(vector, cell_type, level, copy_number)
        list = []
        if level == :high
          list << "integrating #{vector.name} into #{cell_type} is the highest risk tier " \
                  "here; consider an RNP with no integration, or a landing-site integrase"
        end
        if copy_number && copy_number > 3
          list << "copy number #{copy_number} per cell is above the 2–3 most protocols cap " \
                  "at; each extra copy is another insertion"
        end
        list << "the transposase must be transient, or it will remobilise the cargo" if
          vector.name == :transposon
        list
      end
    end
  end
end
