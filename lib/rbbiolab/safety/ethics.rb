# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require_relative "../errors"
require_relative "gate"

module RbBioLab
  module Safety
    # The committee: which one decides, what it is given, and what its answer
    # means for the work.
    #
    #   review = RbBioLab::Safety::Ethics.review(:clinical_trial)
    #   review.committee   # who decides
    #   review.documents   # what the submission has to contain
    #   review.decisions   # what can come back, and what each means
    #
    # A committee decision is a gate like the germline one, not a formality
    # before the real work: until it is favourable, the study does not start.
    # RbBioLab AI models that by naming the decision states and by refusing to
    # mark a submission complete while a required document is missing.
    module Ethics
      # The kinds of study, and the committee each goes to in Poland.
      STUDIES = {
        laboratory: {
          committee: "institutional biosafety committee (komisja ds. GMO i bezpieczeństwa " \
                     "biologicznego)",
          basis: "institutional rules and the GMO act",
          note: "Cell-line work with no human subject and no identifiable donor material."
        },
        human_material: {
          committee: "komisja bioetyczna at the institution",
          basis: "ustawa z dnia 5 grudnia 1996 r. o zawodach lekarza i lekarza dentysty, " \
                 "art. 29, and the institution's own rules",
          note: "Research on material or data from identifiable people, outside a " \
                "clinical trial of a medicinal product."
        },
        clinical_trial: {
          committee: "Naczelna Komisja Bioetyczna",
          basis: "ustawa z dnia 9 marca 2023 r. o badaniach klinicznych produktów " \
                 "leczniczych stosowanych u ludzi, art. 15–16",
          note: "A trial of a medicinal product, assessed together with the decision " \
                "of the President of URPL."
        }
      }.freeze

      # The documents each kind of submission has to carry.
      DOCUMENTS = {
        laboratory: %w[risk_assessment containment_plan waste_plan],
        human_material: %w[protocol consent_form information_sheet data_plan
                           investigator_cv],
        clinical_trial: %w[protocol investigator_brochure consent_form information_sheet
                           data_plan insurance investigator_cv manufacturing_summary
                           non_clinical_summary]
      }.freeze

      # What a document is for, so a missing one can be explained.
      PURPOSES = {
        "risk_assessment" => "what could go wrong in the laboratory and what is done about it",
        "containment_plan" => "the containment the work is done under",
        "waste_plan" => "how modified material is inactivated and disposed of",
        "protocol" => "what is done, to whom, and what is measured",
        "investigator_brochure" => "everything known about the product so far",
        "consent_form" => "what the participant signs",
        "information_sheet" => "what the participant is told before signing",
        "data_plan" => "where the data goes, who sees it, and when it is deleted",
        "insurance" => "cover for the participants",
        "investigator_cv" => "that the people running it are qualified to",
        "manufacturing_summary" => "how the product is made and released",
        "non_clinical_summary" => "the animal and laboratory evidence behind the first dose"
      }.freeze

      # What a committee's answer can be.
      DECISIONS = {
        favourable: "the study may start, subject to any condition in the opinion",
        conditional: "the study may not start until the stated conditions are met",
        unfavourable: "the study does not go ahead in this form",
        pending: "no answer yet; the study has not been approved by default"
      }.freeze

      # The submission's state against what the committee needs.
      Submission = Struct.new(:study, :committee, :basis, :documents, :missing, :decisions,
                              :notes, keyword_init: true) do
        # True when every required document is present.
        def complete? = missing.empty?

        # True when a committee has given a favourable answer.
        def cleared?(decision) = decision.to_s.to_sym == :favourable
      end

      module_function

      # :call-seq:
      #   Ethics.review(study, provided: []) -> submission
      #
      # What this kind of study is submitted to, what the submission needs, and
      # what is not there yet.
      def review(study, provided: [])
        study = study.to_s.to_sym
        entry = STUDIES[study] or raise Error, "unknown study kind #{study.inspect}"
        required = DOCUMENTS.fetch(study)
        have = provided.map(&:to_s)
        Submission.new(
          study: study, committee: entry[:committee], basis: entry[:basis],
          documents: required.map { |name| { name: name, purpose: PURPOSES[name] } },
          missing: (required - have).map { |name| { name: name, purpose: PURPOSES[name] } },
          decisions: DECISIONS, notes: [entry[:note], DEFAULT_NOTE]
        ).freeze
      end

      # Said with every submission, because the opposite is the common error.
      DEFAULT_NOTE = "No answer is not an approval: until the opinion is favourable, the " \
                     "study has not been approved."

      # :call-seq:
      #   Ethics.study_for(design) -> symbol
      #
      # The kind of study a design implies: a trial where it is given to a
      # person, human material where it uses identifiable donor material, and
      # laboratory work otherwise.
      def study_for(design)
        design = design.to_h.transform_keys { |key| key.to_s.to_sym }
        return :clinical_trial if design[:subjects].to_s == "patients" || design[:trial]
        return :human_material if design[:patient_variants] || design[:donor_material]

        :laboratory
      end
    end
  end
end
