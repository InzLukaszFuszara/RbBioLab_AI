# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require_relative "../errors"
require_relative "../evidence"
require_relative "../immunogenicity"

module RbBioLab
  module Immunogenicity
    # The experiment that tests the prediction: immunoprecipitate the HLA
    # molecules and read what was in them.
    #
    # Everything else in this module is a hypothesis. Immunopeptidomics is how
    # the hypothesis is tested — the peptides actually presented by the cells
    # that received the editor, read by mass spectrometry rather than inferred
    # from a sequence. This module writes the experiment down: what is needed,
    # what each control rules out, and what a negative result does and does not
    # mean.
    #
    # It runs nothing. The search engines are a licence question of their own:
    # MSFragger is academic-use-only and DIA-NN has required a paid licence
    # since 1.9.2, so neither can ship here, and the pipeline writer of this
    # project writes inputs rather than executing them.
    module Peptidomics
      # What the experiment needs, with why each figure is what it is.
      REQUIREMENTS = {
        cells: { value: "1e8 cells per replicate as a starting point",
                 note: "HLA immunoprecipitation is material-hungry: a presented peptide is " \
                       "present in copies per cell, not in the amounts a proteomics experiment " \
                       "usually works with. Fewer cells is possible with a sensitive " \
                       "instrument and costs sensitivity for the low-abundance peptides, which " \
                       "is where an editor's peptides will be." },
        antibody: { value: "W6/32 for class I, L243 or a pan-DR antibody for class II",
                    note: "W6/32 binds assembled class I of every common allele, so it " \
                          "captures the whole class I ligandome rather than one allele's." },
        typing: { value: "the donor's four-digit HLA type",
                  note: "a peptide cannot be assigned to an allele the donor does not carry, " \
                        "and a ligandome without the type is a list without an owner." },
        instrument: { value: "a high-resolution mass spectrometer with data-dependent or " \
                             "data-independent acquisition",
                      note: "the method decides what can be found: DIA sees more of the " \
                            "low-abundance peptides and needs a library or a licensed search " \
                            "engine this project does not ship." },
        replicates: { value: "three biological replicates per condition",
                      note: "a peptide seen once in one replicate is a hypothesis; the " \
                            "reproducibility across replicates is the result." }
      }.freeze

      # The controls, and what each one rules out.
      CONTROLS = {
        unedited: "the same cells without the editor: a peptide present in both is not the " \
                  "editor's, however convincing its spectrum",
        isotype: "an isotype-matched antibody instead of the anti-HLA one: this is what " \
                 "separates a presented peptide from a peptide that stuck to the beads",
        spike: "a synthetic heavy-labelled version of the peptide you care about: it tells you " \
               "whether the instrument could have seen that peptide at all, which is the " \
               "question a negative result turns on",
        time: "a second time point after the editor is gone: a peptide presented during the " \
              "exposure and not afterwards is a different risk from one that persists"
      }.freeze

      # Said whenever nothing was found.
      ABSENCE_IS_NOT_ABSENCE =
        "Not finding a peptide is not evidence that it was not presented. A ligandome " \
        "experiment samples a fraction of what is there, and a peptide can be missed for its " \
        "hydrophobicity, its charge, its length, the instrument's duty cycle or the depth of " \
        "the run. Only a heavy-labelled synthetic spike of the peptide you are asking about " \
        "turns a negative result into an answer, and then only for that peptide."

      # Said on every plan.
      NOT_A_SAFETY_RESULT =
        "This experiment says which peptides were presented by these cells under these " \
        "conditions. It does not say whether a patient will mount a response, and this " \
        "application does not say that a construct is safe for a patient."

      module_function

      # What the experiment needs.
      def requirements = REQUIREMENTS

      # The controls, and what each rules out.
      def controls = CONTROLS

      # :call-seq:
      #   Peptidomics.plan(antigen:, mhc_class: :i, peptides: []) -> Hash
      #
      # The experiment written down for one antigen, with the peptides the
      # prediction says to look for.
      def plan(antigen:, mhc_class: :i, peptides: [])
        raise ValidationError, "name the antigen the experiment is about" if
          antigen.to_s.empty?

        { antigen: antigen.to_s, mhc_class: mhc_class.to_s.to_sym,
          requirements: REQUIREMENTS.transform_values { |entry| entry[:value] },
          reasoning: REQUIREMENTS.transform_values { |entry| entry[:note] },
          controls: CONTROLS,
          targets: Array(peptides).map(&:to_s),
          claims: [Evidence.claim("the peptides this experiment would test for #{antigen}",
                                  :inferred,
                                  source: "the peptide list of this project's epitope map")],
          notes: notes_for(mhc_class, Array(peptides)) }
      end

      # :call-seq:
      #   Peptidomics.read(found, expected:) -> Hash
      #
      # What a result means: which predicted peptides were seen, which were not,
      # and what the second group does not establish.
      def read(found, expected:)
        seen = Array(found).map { |peptide| peptide.to_s.upcase }
        wanted = Array(expected).map { |peptide| peptide.to_s.upcase }
        confirmed = wanted & seen
        missing = wanted - seen
        { presented: confirmed, not_found: missing, unexpected: (seen - wanted),
          claims: confirmed.map do |peptide|
            Evidence.claim("#{peptide} was presented by these cells", :measured_here,
                           source: "HLA immunoprecipitation and mass spectrometry").to_h
          end,
          notes: read_notes(confirmed, missing, seen - wanted) }
      end

      # What the designer has to be told about the plan.
      def notes_for(mhc_class, peptides)
        notes = [NOT_A_SAFETY_RESULT]
        if mhc_class.to_s.to_sym == :ii
          notes << "Class II ligandomes are harder: the peptides are longer, ragged at both " \
                   "ends and come in nested sets, so the same core appears as several " \
                   "identifications. Count cores, not peptides."
        end
        notes << if peptides.empty?
                   "No target peptides were given, so this is an untargeted run: it will find " \
                     "what it finds. A targeted question needs the synthetic spike, which needs " \
                     "the peptide named in advance."
                 else
                   "#{peptides.length} peptide(s) are the targets. Order heavy-labelled " \
                     "versions of them before the run, not after it: without the spike a " \
                     "negative result for those peptides cannot be interpreted."
                 end
        notes << "The search engines worth using are licence-restricted — MSFragger is " \
                 "academic-use-only and DIA-NN has required a paid licence since 1.9.2 — so " \
                 "this application writes the inputs and runs nothing."
        notes
      end

      # What the designer has to be told about the result.
      def read_notes(confirmed, missing, unexpected)
        notes = [NOT_A_SAFETY_RESULT]
        notes << ABSENCE_IS_NOT_ABSENCE unless missing.empty?
        unless confirmed.empty?
          notes << "#{confirmed.length} predicted peptide(s) were found in the ligandome. That " \
                   "is a measurement, and it outranks every prediction in this module."
        end
        unless unexpected.empty?
          notes << "#{unexpected.length} peptide(s) were presented that the prediction did not " \
                   "name. Those are the interesting ones: a prediction's misses are harder to " \
                   "notice than its hits, and they are the reason the experiment is run."
        end
        notes
      end

      private_class_method :notes_for, :read_notes
    end
  end
end
