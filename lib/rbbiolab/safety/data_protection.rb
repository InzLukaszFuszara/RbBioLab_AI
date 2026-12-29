# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require_relative "../errors"
require_relative "gate"
require_relative "consent"

module RbBioLab
  module Safety
    # Genetic data under the GDPR, and where this project keeps it.
    #
    #   check = RbBioLab::Safety::DataProtection.check(project, consent: record)
    #   check.special_category?   # => true, wherever a variant file is attached
    #   check.obligations         # what follows from that
    #   check.findings            # what the project does not yet satisfy
    #
    # Data about a person's genome is special-category personal data under
    # Article 9(1) of the GDPR. Processing it is forbidden unless one of the
    # Article 9(2) grounds applies — in research, usually explicit consent
    # under (a) or scientific research under (j) with the Article 89
    # safeguards. That is not paperwork around the work; it is the condition
    # on which the work is lawful at all.
    #
    # RbBioLab AI's own answer to the storage question is fixed and is not
    # configurable: a variant file is referenced by path and never copied into
    # the project file, and nothing in this project sends genetic data to a
    # network service. The check reports that as a property of the design, not
    # as a promise about the environment it runs in.
    module DataProtection
      # The grounds under Article 9(2) that a research project ordinarily uses.
      GROUNDS = {
        explicit_consent: "Article 9(2)(a): the donor gave explicit consent for the purpose",
        research: "Article 9(2)(j): scientific research, with the Article 89(1) safeguards " \
                  "— minimisation, pseudonymisation where the purpose allows it",
        public_health: "Article 9(2)(i): public health, on the basis of Union or member " \
                       "state law"
      }.freeze

      # What processing genetic data brings with it.
      OBLIGATIONS = [
        "a record of processing activities (Article 30)",
        "a data protection impact assessment, because genetic data processed on a large " \
        "scale is listed in Article 35(3)(b)",
        "pseudonymisation of the identifiers kept with the variants (Article 89(1))",
        "a retention period, and deletion when it ends (Article 5(1)(e))",
        "a transfer assessment before any data leaves the controller (Chapter V)"
      ].freeze

      # What the local store guarantees, stated as design properties.
      LOCAL_STORE = [
        "a patient variant file is referenced by its path and is never copied into the " \
        "project file",
        "no part of RbBioLab AI sends genetic data to a network service",
        "reference data is fetched into a cache; patient data never leaves the machine"
      ].freeze

      # The result of a check.
      Check = Struct.new(:special_category, :ground, :obligations, :guarantees, :findings,
                         :notes, keyword_init: true) do
        # True when the project holds special-category data.
        def special_category? = special_category

        # True when nothing was found that the project has to put right.
        def clean? = findings.empty?
      end

      module_function

      # :call-seq:
      #   DataProtection.check(project, consent: nil) -> check
      #
      # Whether the project holds genetic data about a person, on what ground,
      # and what it does not yet satisfy.
      def check(project, consent: nil)
        variants = variant_paths(project)
        special = !variants.empty?
        ground = ground_for(consent)
        Check.new(
          special_category: special, ground: ground,
          obligations: special ? OBLIGATIONS : [], guarantees: LOCAL_STORE,
          findings: findings_for(project, variants, consent, special),
          notes: notes_for(variants)
        ).freeze
      end

      # :call-seq:
      #   DataProtection.ground_for(consent) -> string
      #
      # The Article 9(2) ground a consent record supports, or the one that has
      # to be relied on instead when there is no record.
      def ground_for(consent)
        return GROUNDS[:research] if consent.nil?

        review = Consent.review(consent)
        return GROUNDS[:explicit_consent] if review.complete?

        "#{GROUNDS[:research]} — explicit consent cannot be relied on while the record " \
          "is incomplete"
      end

      # Paths of the patient data a project refers to. The kind is compared as
      # a string, because a project read back from its file carries strings
      # where the one in memory carries symbols.
      def variant_paths(project)
        project.experiments.flat_map { |experiment| experiment[:data] }
               .select { |entry| %w[vcf variants].include?(entry[:kind].to_s) }
               .map { |entry| entry[:path] }
      end

      # What the project does not yet satisfy.
      def findings_for(project, variants, consent, special)
        findings = []
        if special && consent.nil?
          findings << "no consent record is attached, so the lawful ground rests on the " \
                      "research exception alone"
        end
        if consent && !Consent.review(consent).complete?
          findings << "the consent record is incomplete: " \
                      "#{Consent.review(consent).missing.map { |m| m[:element] }.join(", ")}"
        end
        findings + retention_findings(project, variants, consent)
      end

      # Findings about how long the data is kept.
      def retention_findings(_project, variants, consent)
        return [] if variants.empty?

        years = consent && consent.to_h.transform_keys(&:to_sym)[:retention_years]
        return ["no retention period is recorded for #{variants.length} patient data file(s)"] if
          years.nil?

        []
      end

      # The sentences the check prints about where the data sits.
      def notes_for(variants)
        return ["No patient data is attached to this project."] if variants.empty?

        ["#{variants.length} patient data file(s) are referenced by path and stay on this " \
         "machine.", *LOCAL_STORE]
      end
    end
  end
end
