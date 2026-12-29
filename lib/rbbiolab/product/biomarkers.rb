# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require_relative "../errors"
require_relative "../evidence"
require_relative "../product"

module RbBioLab
  module Product
    # What the patient's blood is asked, and what each answer is worth.
    #
    # Complement activation is the reason this module exists in the form it
    # does: at the vector doses used systemically it is measured, it moves
    # fast, and the sample has to be taken in a way that does not create the
    # activation it is measuring. Everything else here carries its evidence
    # level, and the methylation clocks carry theirs loudest, because a clock
    # is a research readout and not a statement about anybody's health.
    module Biomarkers
      # One biomarker.
      Marker = Struct.new(:name, :panel, :label, :measured_in, :window, :handling, :level,
                          :what_it_says, :what_it_does_not, :citation, keyword_init: true) do
        # Hash form for reports and the windows.
        def to_h
          { name: name, panel: panel, label: label, measured_in: measured_in, window: window,
            handling: handling, level: level, what_it_says: what_it_says,
            what_it_does_not: what_it_does_not, citation: citation }.compact
        end

        # What can be said about this marker, with its level.
        def claim
          Evidence.claim(what_it_says, level, source: citation || "standard practice")
        end
      end

      # The markers this version knows.
      REGISTRY = {
        c3a: Marker.new(
          name: :c3a, panel: :complement, label: "C3a",
          measured_in: "EDTA plasma", window: "within hours of the infusion",
          handling: "on ice, spun cold, frozen at once: complement activates in the tube, and " \
                    "a mishandled sample reports the handling rather than the patient",
          level: :replicated,
          what_it_says: "that the alternative or classical pathway was engaged",
          what_it_does_not: "say which pathway, or that a clinical event follows",
          citation: "Mendell et al. 2021, Mol Ther 29:464 (complement after high-dose AAV)"
        ),
        c5a: Marker.new(
          name: :c5a, panel: :complement, label: "C5a",
          measured_in: "EDTA plasma", window: "within hours",
          handling: "the same cold chain; C5a is cleared quickly, so a late sample is a " \
                    "negative that means nothing",
          level: :replicated,
          what_it_says: "that the cascade reached the terminal pathway",
          what_it_does_not: "quantify the risk to the kidney or the marrow, which are " \
                            "clinical questions"
        ),
        sc5b9: Marker.new(
          name: :sc5b9, panel: :complement, label: "sC5b-9 (soluble terminal complex)",
          measured_in: "EDTA plasma", window: "hours to days",
          handling: "cold chain again; it is more stable than C5a, which is why it is the one " \
                    "most often reported",
          level: :replicated,
          what_it_says: "that terminal complement was activated, with a longer window than " \
                        "the anaphylatoxins",
          what_it_does_not: "distinguish activation caused by the vector from activation " \
                            "caused by anything else happening to the patient"
        ),
        cytokines: Marker.new(
          name: :cytokines, panel: :inflammation, label: "Cytokine panel (IL-6, TNF, IFN-γ)",
          measured_in: "serum or plasma, consistently one or the other",
          window: "baseline, hours, and days",
          handling: "the same tube type throughout: serum and plasma give different numbers " \
                    "for the same patient",
          level: :replicated,
          what_it_says: "that an inflammatory response is under way",
          what_it_does_not: "name its cause: an infusion reaction, an infection and the " \
                            "underlying disease look alike here"
        ),
        plasma_proteome: Marker.new(
          name: :plasma_proteome, panel: :discovery, label: "Plasma proteome (Olink, SomaScan)",
          measured_in: "plasma, with the platform named because the two do not agree",
          window: "baseline and follow-up",
          handling: "the platforms measure different things at the same name: an Olink NPX " \
                    "value and a SomaScan RFU are not comparable, and neither is an absolute " \
                    "concentration",
          level: :measured_here,
          what_it_says: "which of the panel's analytes moved, relative to this patient's own " \
                        "baseline",
          what_it_does_not: "give a concentration, or transfer to the other platform"
        ),
        antibodies: Marker.new(
          name: :antibodies, panel: :immunity, label: "Antibody kinetics against the vector " \
                                                      "or the editor",
          measured_in: "serum", window: "baseline, then weeks and months",
          handling: "the assay format decides the number, as v2.8.0 says at length: a " \
                    "bridging assay and an ELISA disagree twentyfold on the same question",
          level: :replicated,
          what_it_says: "whether and when an antibody response developed",
          what_it_does_not: "decide eligibility for anything, and a titre is not a rule"
        ),
        methylation_clock: Marker.new(
          name: :methylation_clock, panel: :research, label: "Methylation clock",
          measured_in: "the tissue the clock was trained on, which is usually blood",
          window: "months apart at the shortest",
          handling: "the clock's own version and the array or assay it was trained on belong " \
                    "with every value",
          level: :replicated,
          what_it_says: "a number from a model fitted to a population",
          what_it_does_not: "give a biological age, a prognosis or a health claim about this " \
                            "person, and it is a research readout here for that reason"
        )
      }.freeze

      # Said wherever complement comes up.
      THE_TUBE_IS_PART_OF_THE_ASSAY =
        "Complement activates in the tube. A sample not taken into EDTA, spun cold and frozen " \
        "at once reports its own handling, and the number cannot be told apart from the " \
        "patient's."

      # Said wherever a clock appears.
      A_CLOCK_IS_NOT_AN_AGE =
        "A methylation clock is a number from a model fitted to a population. It is not a " \
        "biological age, not a prognosis and not a health claim about the person measured. It " \
        "appears here as a research readout and carries its evidence level for that reason."

      # Said on every answer.
      NOT_A_CLINICAL_DECISION =
        "No value here decides anything about a patient's care. These are measurements and " \
        "what each is worth; the decision is a clinician's, with the protocol in front of them."

      module_function

      # The panels the markers are grouped into.
      def panels = REGISTRY.each_value.map(&:panel).uniq

      # Every marker this version knows.
      def all = REGISTRY.values

      # The markers of one panel.
      def panel(name)
        found = REGISTRY.each_value.select { |marker| marker.panel == name.to_s.to_sym }
        if found.empty?
          raise UnknownComponentError,
                "unknown panel #{name.inspect}; known: #{panels.join(", ")}"
        end

        found
      end

      # One marker by name.
      def [](name)
        REGISTRY.fetch(name.to_s.tr("-", "_").to_sym) do
          raise UnknownComponentError,
                "unknown biomarker #{name.inspect}; known: #{REGISTRY.keys.join(", ")}"
        end
      end

      # :call-seq:
      #   Biomarkers.plan(panels:, route: nil) -> Hash
      #
      # The sampling plan for a set of panels, with the handling each needs.
      def plan(panels:, route: nil)
        wanted = Array(panels).map { |name| panel(name) }.flatten
        raise ValidationError, "a sampling plan needs at least one panel" if wanted.empty?

        { panels: Array(panels).map(&:to_sym), route: route,
          markers: wanted.map(&:to_h),
          claims: wanted.map { |marker| marker.claim.to_h },
          notes: notes_for(wanted, route) }
      end

      # What the reader has to be told.
      def notes_for(markers, route)
        notes = [NOT_A_CLINICAL_DECISION]
        notes << THE_TUBE_IS_PART_OF_THE_ASSAY if markers.any? { |m| m.panel == :complement }
        notes << A_CLOCK_IS_NOT_AN_AGE if markers.any? { |m| m.panel == :research }
        if markers.any? { |m| m.panel == :complement } && route.to_s.match?(/systemic|intraven/i)
          notes << "Complement activation after a high systemic vector dose is measured, not " \
                   "hypothetical. Take the baseline before the infusion: without it the " \
                   "post-infusion value has nothing to be compared with."
        end
        notes << "Every marker here is compared against this patient's own baseline. A single " \
                 "post-treatment value with no baseline is not a change."
        notes
      end

      private_class_method :notes_for
    end
  end
end
