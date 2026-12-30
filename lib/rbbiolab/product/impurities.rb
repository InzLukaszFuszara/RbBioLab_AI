# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require_relative "../errors"
require_relative "../evidence"
require_relative "../product"

module RbBioLab
  module Product
    # What is in the vial besides the product.
    #
    # An impurity measurement answers a narrower question than it looks like it
    # answers. A host-cell protein assay reports what its antibodies see, and
    # the proteins they do not see are not reported as missing — they are not
    # reported at all. This module says that for each one, and prints no limit.
    module Impurities
      # One kind of impurity.
      Kind = Struct.new(:name, :label, :measured_by, :unit, :blind_spot, :why_it_matters,
                        :citation, keyword_init: true) do
        # Hash form for reports and the windows.
        def to_h
          { name: name, label: label, measured_by: measured_by, unit: unit,
            blind_spot: blind_spot, why_it_matters: why_it_matters, citation: citation }.compact
        end
      end

      # The impurities this version knows.
      REGISTRY = {
        host_cell_proteins: Kind.new(
          name: :host_cell_proteins, label: "Host-cell proteins",
          measured_by: "an ELISA against a host-cell protein antiserum, or mass spectrometry",
          unit: "ng per mg of product",
          blind_spot: "the ELISA reports what its antiserum sees. A protein the antiserum " \
                      "does not bind is not reported as absent: it is not reported. Mass " \
                      "spectrometry names what it finds and misses what is below its depth.",
          why_it_matters: "host-cell proteins are the impurity most often behind an immune " \
                          "response that the product itself does not explain"
        ),
        residual_enzymes: Kind.new(
          name: :residual_enzymes, label: "Residual process enzymes",
          measured_by: "a targeted assay for each enzyme the process used, named one by one",
          unit: "ng per dose",
          blind_spot: "only the enzymes you name are looked for. An enzyme left off the list " \
                      "is not measured, and the result cannot say it was absent.",
          why_it_matters: "a nuclease or protease carried through the process keeps acting " \
                          "in the vial"
        ),
        endotoxin: Kind.new(
          name: :endotoxin, label: "Endotoxin",
          measured_by: "LAL or a recombinant factor C assay",
          unit: "EU per mL, or EU per kg per hour for the route of administration",
          blind_spot: "the assay sees lipopolysaccharide. Other pyrogens are not covered, and " \
                      "a passing endotoxin result is not a pyrogen-free result.",
          why_it_matters: "the acceptable amount depends on the route and the patient's " \
                          "weight, which is why a number without its route means little",
          citation: "Ph. Eur. 2.6.14 and USP <85>; the recombinant alternative is Ph. Eur. 2.6.32"
        ),
        residual_dna: Kind.new(
          name: :residual_dna, label: "Residual host-cell DNA",
          measured_by: "qPCR against a host sequence, with fragment size by electrophoresis",
          unit: "ng per dose, with the fragment-size distribution beside it",
          blind_spot: "qPCR measures the sequence it targets. Total DNA is inferred from it, " \
                      "and the inference assumes the fragmentation the standard had.",
          why_it_matters: "the amount and the fragment length are two different risks and are " \
                          "reported together for that reason"
        ),
        plasmid_backbone: Kind.new(
          name: :plasmid_backbone, label: "Plasmid backbone carried into the vector",
          measured_by: "qPCR or sequencing against the backbone outside the ITRs",
          unit: "share of vector genomes",
          blind_spot: "a qPCR against one backbone region misses packaging of another; " \
                      "sequencing sees what it was asked to look at",
          why_it_matters: "backbone packaging puts an antibiotic-resistance gene into the " \
                          "patient alongside the therapy"
        )
      }.freeze

      # Said on every answer.
      THE_ASSAY_HAS_A_BLIND_SPOT =
        "An impurity assay answers a narrower question than it appears to. What its antibodies " \
        "or its primers do not see is not reported as absent — it is not reported. The blind " \
        "spot is named with each result for that reason."

      # Said on every answer.
      NO_LIMIT_IS_SET =
        "No limit is set here. The acceptable amount depends on the route, the dose and the " \
        "patient, and it is the sponsor's to propose and the regulator's to accept."

      module_function

      # Every impurity this version knows.
      def all = REGISTRY.values

      # One impurity by name.
      def [](name)
        REGISTRY.fetch(name.to_sym) do
          raise UnknownComponentError,
                "unknown impurity #{name.inspect}; known: #{REGISTRY.keys.join(", ")}"
        end
      end

      # :call-seq:
      #   Impurities.report(measured:, enzymes: []) -> Hash
      #
      # The user's own measurements with each assay's blind spot beside them,
      # and the impurities nobody measured named as not measured.
      def report(measured:, enzymes: [])
        given = measured.transform_keys { |key| key.to_s.to_sym }
        unknown = given.keys - REGISTRY.keys
        unless unknown.empty?
          raise UnknownComponentError,
                "#{unknown.join(", ")} is not an impurity this version knows; " \
                "known: #{REGISTRY.keys.join(", ")}"
        end

        { measured: given.map { |name, value| row_for(name, value) },
          not_measured: (REGISTRY.keys - given.keys).map { |name| REGISTRY[name].label },
          enzymes: Array(enzymes),
          claims: given.keys.map { |name| claim_for(name, given[name]).to_h },
          notes: notes_for(given, enzymes) }
      end

      # One measurement with the assay's own limits beside it.
      def row_for(name, value)
        kind = REGISTRY.fetch(name)
        kind.to_h.merge(value: value,
                        stated_as: "#{value} #{kind.unit}",
                        compared_against: "nothing: no limit is set here")
      end

      # What can be said about one measurement.
      def claim_for(name, value)
        kind = REGISTRY.fetch(name)
        Evidence.claim("#{kind.label} measured at #{value} #{kind.unit}", :measured_here,
                       source: "the user's own assay")
      end

      # What the reader has to be told.
      def notes_for(given, enzymes)
        notes = [THE_ASSAY_HAS_A_BLIND_SPOT, NO_LIMIT_IS_SET]
        if given.key?(:residual_enzymes) && Array(enzymes).empty?
          notes << "No process enzyme was named, so this residual-enzyme figure is a number " \
                   "without a subject: the assay looks for the enzymes you list and for " \
                   "nothing else."
        end
        if given.key?(:endotoxin)
          notes << "An endotoxin figure without its route of administration and the patient's " \
                   "weight cannot be compared with anything."
        end
        unless (REGISTRY.keys - given.keys).empty?
          notes << "An impurity that was not measured is not absent. The ones missing here " \
                   "are listed so that the gap is on the page rather than in the reader's head."
        end
        notes
      end

      private_class_method :row_for, :claim_for, :notes_for
    end
  end
end
