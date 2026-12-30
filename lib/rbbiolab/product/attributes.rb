# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require_relative "../errors"
require_relative "../evidence"
require_relative "../product"

module RbBioLab
  module Product
    # The quality attributes of each kind of product, with how each is measured
    # and what the measurement does not establish.
    #
    # The rule that runs through this module: **no limit is printed here.** A
    # specification says which values are acceptable, and that is the sponsor's
    # to propose and the regulator's to accept. What this application does is
    # name the attribute, say how it is measured, and say what the number does
    # and does not mean.
    module Attributes
      # One attribute of a product.
      Attribute = Struct.new(:name, :product, :label, :measured_by, :tells, :does_not_tell,
                             :citation, keyword_init: true) do
        # Hash form for reports, the command line and the windows.
        def to_h
          { name: name, product: product, label: label, measured_by: measured_by,
            tells: tells, does_not_tell: does_not_tell, citation: citation }.compact
        end

        # What can be said about measuring this attribute.
        def claim
          Evidence.claim("#{label} is measured by #{measured_by}", :replicated,
                         source: citation || "standard practice in the field")
        end
      end

      # The attributes this version knows, by product.
      REGISTRY = {
        cas_identity: Attribute.new(
          name: :cas_identity, product: :rnp, label: "Cas protein identity and intact mass",
          measured_by: "intact-mass LC-MS against the expected mass, and peptide mapping " \
                       "for sequence coverage",
          tells: "that the protein in the vial is the protein intended, and where it differs",
          does_not_tell: "whether it is active: mass is identity, not function, and a " \
                         "correctly-massed protein can be entirely inactive"
        ),
        cas_purity: Attribute.new(
          name: :cas_purity, product: :rnp, label: "Purity of the protein preparation",
          measured_by: "size-exclusion chromatography and SDS-PAGE, with the method stated " \
                       "because the two disagree on what counts as one species",
          tells: "the share of the preparation that is monomeric protein",
          does_not_tell: "what the rest is: a purity figure names no impurity, and the " \
                         "impurity is usually the question"
        ),
        protein_to_guide: Attribute.new(
          name: :protein_to_guide, product: :rnp, label: "Protein-to-guide ratio",
          measured_by: "quantifying each component separately, then the complexed fraction",
          tells: "how much of the protein is loaded with a guide, which is what the dose " \
                 "actually consists of",
          does_not_tell: "that the complex will stay assembled through delivery"
        ),
        aggregation: Attribute.new(
          name: :aggregation, product: :rnp, label: "Aggregation",
          measured_by: "dynamic light scattering and SEC, which see different size ranges",
          tells: "whether the preparation holds species larger than the monomer",
          does_not_tell: "whether those species are immunogenic, which is an assay of its " \
                         "own and not inferred from a size"
        ),
        capsid_stoichiometry: Attribute.new(
          name: :capsid_stoichiometry, product: :aav, label: "VP1:VP2:VP3 stoichiometry",
          measured_by: "capillary electrophoresis or intact-mass MS of the denatured capsid",
          tells: "the ratio of the three capsid proteins, which VP1's phospholipase domain " \
                 "makes functionally relevant",
          does_not_tell: "infectivity: the ratio is one input to it and not a measure of it",
          citation: "Sommer et al. 2003, Mol Ther 7:122"
        ),
        empty_capsids: Attribute.new(
          name: :empty_capsids, product: :aav, label: "Empty against full capsids",
          measured_by: "analytical ultracentrifugation, charge-detection MS, or the " \
                       "260/280 ratio, which disagree and are not interchangeable",
          tells: "what share of the capsids carry a genome",
          does_not_tell: "whether the genome in the full ones is the intended one and " \
                         "intact, which needs sequencing of its own"
        ),
        capsid_ptms: Attribute.new(
          name: :capsid_ptms, product: :aav, label: "Capsid post-translational modifications",
          measured_by: "peptide mapping of the capsid proteins",
          tells: "which residues carry modifications in this preparation",
          does_not_tell: "what they do to tropism or immunogenicity, which is measured and " \
                         "not inferred from the modification"
        ),
        population_purity: Attribute.new(
          name: :population_purity, product: :cell, label: "Population purity",
          measured_by: "flow cytometry against the markers that define the intended cells",
          tells: "the share of the product that carries those markers",
          does_not_tell: "that the rest is harmless, or that the marker-positive cells are " \
                         "all edited: those are two further questions"
        ),
        residual_editor: Attribute.new(
          name: :residual_editor, product: :cell, label: "Residual editor",
          measured_by: "targeted mass spectrometry for the protein, qPCR or ddPCR for its " \
                       "nucleic acid",
          tells: "how much of the editor is left in the product at release",
          does_not_tell: "how long it went on editing, which is what an off-target assay " \
                         "answers"
        ),
        product_epigenome: Attribute.new(
          name: :product_epigenome, product: :cell,
          label: "The product's own epigenetic profile",
          measured_by: "the assays of v2.9.0, run on the product rather than on a model",
          tells: "the state the cells are in at release, which for an epigenetic therapy is " \
                 "the product rather than a property of it",
          does_not_tell: "that the state will hold in the patient, which is the durability " \
                         "question and is measured over time"
        )
      }.freeze

      # Said on every answer this module gives.
      NO_SPECIFICATION =
        "No limit is set here and no attribute is called acceptable. A specification is the " \
        "sponsor's to propose and the regulator's to accept; this application names the " \
        "attribute, says how it is measured, and says what the number does not establish."

      # Said wherever a release decision could be read into an answer.
      NOT_A_RELEASE =
        "This is not a release decision. Nothing here releases a batch, and a complete set of " \
        "measurements is not an authorisation to use the material in a person."

      module_function

      # The products this version characterises.
      def products = REGISTRY.each_value.map(&:product).uniq

      # Every attribute this version knows.
      def all = REGISTRY.values

      # The attributes of one product.
      def for(product)
        found = REGISTRY.each_value.select { |attribute| attribute.product == product.to_sym }
        if found.empty?
          raise UnknownComponentError,
                "no attributes for #{product.inspect}; known: #{products.join(", ")}"
        end

        found
      end

      # One attribute by name.
      def [](name)
        REGISTRY.fetch(name.to_sym) do
          raise UnknownComponentError,
                "unknown attribute #{name.inspect}; known: #{REGISTRY.keys.join(", ")}"
        end
      end

      # :call-seq:
      #   Attributes.panel(product, measured: {}) -> Hash
      #
      # The attributes of a product, with the user's own measurements placed
      # beside them and nothing judged.
      def panel(product, measured: {})
        attributes = self.for(product)
        given = measured.transform_keys { |key| key.to_s.to_sym }
        { product: product.to_sym,
          attributes: attributes.map { |attribute| row_for(attribute, given) },
          missing: attributes.map(&:name) - given.keys,
          claims: attributes.map { |attribute| attribute.claim.to_h },
          notes: notes_for(attributes, given) }
      end

      # One attribute with whatever the user measured for it.
      def row_for(attribute, given)
        attribute.to_h.merge(measured: given[attribute.name],
                             compared_against: if given[attribute.name]
                                                 "nothing: no limit is " \
                                                   "set here"
                                               end).compact
      end

      # What the reader has to be told.
      def notes_for(attributes, given)
        notes = [NO_SPECIFICATION, NOT_A_RELEASE]
        missing = attributes.map(&:name) - given.keys
        unless missing.empty?
          notes << "Not measured here: #{missing.join(", ")}. An attribute with no measurement " \
                   "is missing, not passing."
        end
        notes << "Every method named here has a sibling that disagrees with it. Where two " \
                 "methods can answer one attribute, record which one produced the number."
        notes
      end

      private_class_method :row_for, :notes_for
    end
  end
end
