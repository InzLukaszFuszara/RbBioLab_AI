# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require_relative "../errors"
require_relative "../evidence"
require_relative "../effector"

module RbBioLab
  module Effector
    # Turning an editor off, and turning it on only where it is wanted.
    #
    # For a nuclease the argument for control is off-target cutting: the longer
    # the enzyme is present, the more sites it reaches. For an epigenetic
    # effector the argument is sharper. The whole claim of module 16 is that a
    # mark can outlast the effector that wrote it, and that claim cannot be
    # read at all unless the effector is known to be gone. A degron that ends
    # the exposure on a known day is what turns "the mark persisted" into a
    # measurement instead of an assumption.
    #
    #   RbBioLab::Effector::Control.options(:degron)
    #   RbBioLab::Effector::Control.plan(:dTAG, duration_hours: 48)
    module Control
      # Said on every control plan.
      OFF_IS_MEASURED =
        "An editor being off is a measurement, not a setting. Show that the protein is gone — " \
        "by western blot or by the tag you built in — before reading anything that happens " \
        "afterwards as the effector's absence. A ligand withdrawn is not a protein degraded."

      # One way of controlling an editor.
      Method = Struct.new(:name, :kind, :label, :acts_on, :onset, :reversible, :evidence,
                          :citation, :needs, :note, keyword_init: true) do
        # Hash form for reports, the command line and the windows.
        def to_h
          { name: name, kind: kind, label: label, acts_on: acts_on, onset: onset,
            reversible: reversible, evidence: evidence, citation: citation, needs: needs,
            note: note }
        end

        # What can be said about this method, with its level.
        def claim
          Evidence.claim("#{label}: #{note}", evidence, source: citation)
        end
      end

      # The control methods this version designs with.
      REGISTRY = {
        dTAG: Method.new(
          name: :dTAG, kind: :degron, label: "FKBP12 F36V degron with dTAG-13", acts_on: :protein,
          onset: "within one to four hours of adding the ligand", reversible: true,
          evidence: :replicated,
          citation: "Nabet et al. 2018, Nat Chem Biol 14:431",
          needs: "the degron fused to the editor; the ligand added to the medium",
          note: "degrades the fusion itself, so the exposure ends at a time you choose rather " \
                "than when the promoter runs down"
        ),
        AID: Method.new(
          name: :AID, kind: :degron, label: "Auxin-inducible degron (mAID with OsTIR1)",
          acts_on: :protein, onset: "within one to two hours of adding auxin", reversible: true,
          evidence: :replicated, citation: "Nishimura et al. 2009, Nat Methods 6:917",
          needs: "the degron on the editor and OsTIR1 expressed in the same cell: two " \
                 "constructs to deliver, which is a real cost in a primary cell",
          note: "fast and well characterised, with measurable basal degradation before any " \
                "auxin is added"
        ),
        AcrIIA4: Method.new(
          name: :AcrIIA4, kind: :inhibitor, label: "Anti-CRISPR AcrIIA4", acts_on: :activity,
          onset: "as soon as it is present", reversible: false, evidence: :replicated,
          citation: "Rauch et al. 2017, Cell 168:150; Shin et al. 2017, Sci Adv 3:e1701620",
          needs: "delivered as protein, mRNA or a second construct, timed after the editing " \
                 "window",
          note: "blocks SpCas9 by occupying the PAM-interacting site, which lowers off-target " \
                "cutting when given some hours after the editor"
        ),
        "doxycycline-on": Method.new(
          name: :"doxycycline-on", kind: :inducible, label: "Tet-On promoter (rtTA)",
          acts_on: :expression, onset: "hours, limited by transcription and translation",
          reversible: true, evidence: :replicated,
          citation: "Gossen and Bujard 1992, PNAS 89:5547",
          needs: "rtTA in the same cell and doxycycline in the medium",
          note: "controls how much editor is made, not how much is present: protein already " \
                "translated stays until it is degraded or diluted"
        ),
        "split-rapamycin": Method.new(
          name: :"split-rapamycin", kind: :dimerisation,
          label: "Rapamycin-dimerised split Cas9 (FRB/FKBP)", acts_on: :activity,
          onset: "within hours of adding rapamycin", reversible: false,
          evidence: :published_once, citation: "Zetsche et al. 2015, Nat Biotechnol 33:139",
          needs: "both halves in the same cell plus rapamycin, which is itself a potent " \
                 "immunosuppressant",
          note: "no activity until the two halves are brought together, at the cost of a lower " \
                "ceiling than the unsplit enzyme"
        ),
        "tissue-promoter": Method.new(
          name: :"tissue-promoter", kind: :spatial, label: "Tissue-restricted promoter",
          acts_on: :expression, onset: "whenever that tissue expresses it", reversible: false,
          evidence: :replicated,
          citation: "see the promoter's own characterisation in the tissue you intend",
          needs: "a promoter characterised in your target tissue, and the cargo room for it",
          note: "restricts where the editor is made; leakiness in other tissues is a property " \
                "of the promoter and has to be read from its own data, not assumed"
        )
      }.freeze

      module_function

      # Every control method, or those of one kind: +:degron+, +:inhibitor+,
      # +:inducible+, +:dimerisation+ or +:spatial+.
      def options(kind = nil)
        return REGISTRY.values if kind.nil?

        REGISTRY.each_value.select { |method| method.kind == kind.to_sym }
      end

      # The kinds of control this version knows.
      def kinds = REGISTRY.each_value.map(&:kind).uniq

      # One control method by name.
      def [](name)
        REGISTRY.fetch(name.to_sym) do
          raise UnknownComponentError,
                "unknown control method #{name.inspect}; known: #{REGISTRY.keys.join(", ")}"
        end
      end

      # :call-seq:
      #   Control.plan(name, duration_hours: nil) -> Hash
      #
      # One control method applied to an exposure of a stated length, with what
      # has to be measured for the exposure to mean anything.
      def plan(name, duration_hours: nil)
        method = self[name]
        { method: method.to_h, duration_hours: duration_hours,
          claims: [method.claim.to_h],
          notes: notes_for(method, duration_hours),
          measurements: measurements_for(method) }
      end

      # What the designer has to be told about this method.
      def notes_for(method, duration_hours)
        notes = [OFF_IS_MEASURED]
        if method.acts_on == :expression
          notes << "This acts on expression, not on the protein already made. The exposure " \
                   "ends when that protein is degraded or diluted out, which is later than " \
                   "the ligand change and is itself worth measuring."
        end
        notes << "This method is not reversible once applied." unless method.reversible
        if duration_hours
          notes << "An exposure of #{duration_hours} hours: record when the ligand was changed " \
                   "and when the protein was last detected, because the second is the number " \
                   "a persistence claim rests on."
        end
        if method.needs.include?("construct")
          notes << "Every control component costs cargo and, in a viral vector, a second " \
                   "construct is a second transduction."
        end
        notes
      end

      # What has to be measured.
      def measurements_for(method)
        ["The editor's level over time, by the tag in the construct or by antibody.",
         "The intended activity while the editor is on, in the same cells.",
         if method.acts_on == :activity
           "Activity after the inhibitor, since the protein is " \
             "still present and only blocked."
         else
           "The protein's disappearance, not only the ligand change."
         end]
      end

      private_class_method :notes_for, :measurements_for
    end
  end
end
