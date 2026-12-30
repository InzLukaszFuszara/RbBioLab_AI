# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require_relative "form"
require_relative "result"

module RbBioLab
  module Gui
    # The windows of the product-characterisation module, added in v2.11.0: the
    # quality attributes, the impurities, the sequence liabilities, the patient
    # biomarkers and the durability question.
    #
    # What these windows hold to:
    #
    # * **No limit, no specification, no release.** No window prints an
    #   acceptance criterion or says a value is within limits: that is the
    #   sponsor's to propose and the regulator's to accept. Each measurement is
    #   shown with "compared against: nothing, no limit is set here", which is
    #   the honest answer rather than a blank column.
    # * **An attribute that was not measured is missing, not passing**, and the
    #   window names the ones nobody measured.
    # * **An impurity assay's blind spot is on screen with its result.** What
    #   an antiserum or a primer pair does not see is not reported as absent.
    # * **A motif is not a rate.** The stability window says on every answer
    #   that a liability is a place to watch in a study, not a defect, and no
    #   shelf life is calculated.
    # * **A methylation clock is not a biological age**, a prognosis or a
    #   health claim, and it appears as a research readout with its evidence
    #   level.
    # * **Durability is the interval it was measured over.** Nothing here is
    #   permanent, and an effect with no interval has no claim rather than a
    #   weak one.
    module ProductWindows
      # What each command asks for, and whether it can run without it.
      ASKS = {
        attributes: { keys: %i[product attributes], required: [] },
        impurities: { keys: %i[impurities enzymes], required: [] },
        stability: { keys: %i[residues liabilities conditions], required: [] },
        biomarkers: { keys: %i[panels biomarker delivery], required: [] },
        durability: { keys: %i[mark dividing interval per_cell], required: %i[mark] }
      }.freeze

      # Where leaving a field empty would otherwise answer for the user.
      DEFAULTS = { attributes: { product: "rnp" } }.freeze

      module_function

      # Whether this module runs a command.
      def runs?(id) = ASKS.key?(id.to_sym)

      # What the window says is running while a command runs.
      def label(id)
        { attributes: "Quality attributes", impurities: "What else is in the vial",
          stability: "Sequence liabilities", biomarkers: "Patient biomarkers",
          durability: "Does the effect hold" }.fetch(id.to_sym, id.to_s.capitalize)
      end

      # Scanning a long protein sequence is the work here worth showing
      # progress for.
      def long?(id, _document) = id.to_sym == :stability

      # The form a command's window shows, prefilled from what is open.
      def form(id, document)
        asks = ASKS.fetch(id.to_sym)
        form = Form.new(id.to_sym, asks[:keys], required: asks[:required])
        asks[:keys].each do |key|
          value = document[key] || DEFAULTS.dig(id.to_sym, key)
          form.set(key, value) unless value.nil?
        end
        form
      end

      # Carries out a command with what the form holds.
      def run(id, document, values, _token = nil)
        send("run_#{id}", document, values)
      rescue SafetyRefusal => e
        Result.refusal("Refused: #{label(id)}", e.reasons)
      end

      # +attributes+: the attributes of a product, with nothing judged.
      def run_attributes(_document, values)
        answer = RbBioLab::Product::Attributes.panel(
          values[:product].to_s.empty? ? "rnp" : values[:product],
          measured: values[:attributes] || {}
        )
        rows = answer[:attributes].map do |attribute|
          [attribute[:label], if attribute[:measured].to_s.empty?
                                "not measured"
                              else
                                attribute[:measured].to_s
                              end,
           attribute[:compared_against].to_s, attribute[:measured_by],
           attribute[:does_not_tell]]
        end
        Result.table(attributes_title(answer),
                     %w[ATTRIBUTE MEASURED COMPARED_AGAINST METHOD DOES_NOT_TELL_YOU], rows,
                     notes: answer[:notes])
      end

      # The title says how much of the panel is measured, not whether it passes.
      def attributes_title(answer)
        measured = answer[:attributes].count { |attribute| !attribute[:measured].to_s.empty? }
        "#{answer[:product]}: #{measured} of #{answer[:attributes].length} attribute(s) " \
          "measured, none judged"
      end

      # +impurities+: what else is in the vial, with the blind spots.
      def run_impurities(_document, values)
        answer = RbBioLab::Product::Impurities.report(
          measured: values[:impurities] || {}, enzymes: Array(values[:enzymes])
        )
        rows = answer[:measured].map do |entry|
          [entry[:label], entry[:stated_as], entry[:compared_against], entry[:blind_spot]]
        end + answer[:not_measured].map { |label| [label, "not measured", "—", ""] }
        Result.table("#{answer[:measured].length} impurity measurement(s), " \
                     "#{answer[:not_measured].length} not measured",
                     %w[IMPURITY VALUE COMPARED_AGAINST WHAT_THE_ASSAY_CANNOT_SEE], rows,
                     notes: answer[:notes])
      end

      # +stability+: the liable sites, or what a study has to record.
      def run_stability(_document, values)
        return stability_study(values) unless Array(values[:conditions]).empty?

        answer = RbBioLab::Product::Stability.scan(sequence_of(values[:residues]),
                                                   kinds: Array(values[:liabilities]))
        rows = answer[:sites].first(200).map do |site|
          [site[:residues], site[:position].to_s, site[:label], site[:note]]
        end
        Result.table("#{answer[:sites].length} liable site(s) in #{answer[:residues]} " \
                     "residues, none of them a defect",
                     %w[RESIDUES AT LIABILITY WHAT_DECIDES_THE_RATE], rows,
                     notes: answer[:notes])
      end

      # What a stability study has to record for its result to mean anything.
      def stability_study(values)
        answer = RbBioLab::Product::Stability.study(conditions: Array(values[:conditions]))
        rows = answer[:records].map { |line| ["record", line] }
        Result.table("A study at #{answer[:conditions].join(", ")}: what it has to record",
                     %w[KIND WHAT], rows, notes: answer[:notes])
      end

      # +biomarkers+: what the blood is asked, and what each answer is worth.
      def run_biomarkers(_document, values)
        markers = RbBioLab::Product::Biomarkers
        return one_biomarker(values, markers) unless values[:biomarker].to_s.empty?

        panels = Array(values[:panels]).empty? ? markers.panels : Array(values[:panels])
        answer = markers.plan(panels: panels, route: values[:delivery])
        Result.table("#{answer[:markers].length} marker(s) across " \
                     "#{answer[:panels].length} panel(s)",
                     %w[MARKER PANEL EVIDENCE SAMPLE_AND_HANDLING WHAT_IT_DOES_NOT_SAY],
                     answer[:markers].map { |marker| marker_row(marker) }, notes: answer[:notes])
      end

      # One biomarker on its own.
      def one_biomarker(values, markers)
        marker = markers[values[:biomarker]]
        Result.table(marker.label, %w[MARKER PANEL EVIDENCE SAMPLE_AND_HANDLING
                                      WHAT_IT_DOES_NOT_SAY], [marker_row(marker.to_h)],
                     notes: [marker.what_it_says, markers::NOT_A_CLINICAL_DECISION])
      end

      # One marker as a row.
      def marker_row(marker)
        [marker[:label], marker[:panel].to_s, marker[:level].to_s,
         "#{marker[:measured_in]}, #{marker[:window]}. #{marker[:handling]}",
         marker[:what_it_does_not]]
      end

      # +durability+: whether the effect holds, over the interval measured.
      def run_durability(_document, values)
        answer = RbBioLab::Product::Durability.assess(
          mark: values[:mark], dividing: values[:dividing] ? true : false,
          interval_days: values[:interval], per_cell: values[:per_cell] ? true : false
        )
        rows = answer[:questions].map { |key, question| [key.to_s, question] }
        Result.table(durability_title(answer), %w[QUESTION WHY_IT_DECIDES_THE_ANSWER], rows,
                     notes: answer[:notes] + answer[:claims].map { |claim| claim[:statement] })
      end

      # The title never says permanent, and says plainly where there is no
      # claim at all.
      def durability_title(answer)
        return "#{answer[:mark]}: no interval was given, so there is no durability claim" if
          answer[:interval_days].nil?

        "#{answer[:mark]}: measured over #{answer[:interval_days]} day(s), which is the claim " \
          "— #{answer[:answer].to_s.tr("_", " ")}"
      end

      # A sequence from the user's own file.
      def sequence_of(path)
        raise ValidationError, "give the protein's sequence, or a storage condition" if
          path.to_s.empty?

        File.read(path).lines.reject { |line| line.start_with?(">") }.join.gsub(/\s+/, "")
      end
    end
  end
end
