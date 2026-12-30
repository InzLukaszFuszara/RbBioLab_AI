# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require_relative "form"
require_relative "result"

module RbBioLab
  module Gui
    # The windows of the Delivery tab, and the regulatory path that sits with
    # them: the payload planner, AAV capacity, the LNP formulation,
    # CRISPR-Gold, the integrating vector, electroporation, the animal dose,
    # biodistribution and the jurisdiction's path.
    #
    # Built as the other groups are: parameter keys the command line also
    # takes, and a runner that calls the same domain code.
    #
    # Two promises are load-bearing here, and neither is this module's to make
    # or break:
    #
    # * **No window of this application calculates a dose for a person.** The
    #   refusal is raised by Delivery::Animal and Delivery::Gold, in the domain
    #   layer, for a human species under any of its names. The window shows it
    #   as a refusal in the window itself — not a dialog that can be dismissed
    #   — and no field reaches the decision.
    # * **No quantitative tissue value of our own.** Biodistribution reports
    #   the order a published study found, with its citation. The window adds
    #   nothing to it.
    module DeliveryWindows
      # What each command asks for, and whether it can run without it.
      ASKS = {
        payload: { keys: %i[payload nuclease cargo], required: [] },
        aav: { keys: %i[cargo tissue serotype], required: %i[tissue] },
        lnp: { keys: %i[tissue lnp_payload], required: [] },
        gold: { keys: %i[tissue donor species weight], required: [] },
        integrating: { keys: %i[vector cell_type copies], required: %i[vector cell_type] },
        electroporation: { keys: %i[cell_type cell_count intent], required: %i[cell_type] },
        animal_dose: { keys: %i[species serotype weight level intent], required: %i[species] },
        biodistribution: { keys: %i[serotype administration species tissues], required: [] },
        regulatory_path: { keys: %i[jurisdiction gene cell_type], required: [] }
      }.freeze

      # Where the window's own answer differs from what the field declares. A
      # gold particle is built around a donor, so that window starts with the
      # ssODN the published study used rather than with "not stated".
      DEFAULTS = { gold: { donor: "ssodn" } }.freeze

      module_function

      # Whether this module runs a command.
      def runs?(id) = ASKS.key?(id.to_sym)

      # What the window says is running while a command runs.
      def label(id) = id.to_s.tr("_", " ").capitalize

      # Nothing here reads a genome, so every window runs on the main loop.
      def long?(_id, _document) = false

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

      # :call-seq:
      #   DeliveryWindows.run(id, document, values) -> Result
      #
      # Carries out a command with what the form holds. A refusal from the
      # safety gate is shown as a refusal, in the window, where it cannot be
      # dismissed.
      def run(id, document, values, _token = nil)
        send("run_#{id}", document, values)
      rescue SafetyRefusal => e
        Result.refusal("Refused: #{label(id)}", e.reasons)
      end

      # +payload+: what the editor is made of, and what that costs.
      def run_payload(_document, values)
        plan = RbBioLab::Delivery::Payload.build(values[:payload] || "rnp",
                                                 nuclease: values[:nuclease],
                                                 cargo_length: values[:cargo])
        Result.report(plan.format.label,
                      ["Persistence: #{plan.persistence}", "Onset: #{plan.format.onset}",
                       "Integration risk: #{plan.format.integration_risk}",
                       *plan.guide_modifications.map { |entry| "Chemistry: #{entry.label}" }],
                      notes: plan.warnings + plan.notes)
      end

      # +aav+: whether the cargo fits, and what to do when it does not.
      def run_aav(_document, values)
        plan = RbBioLab::Delivery::Aav.plan(values[:cargo] || 0,
                                            tissue: values[:tissue].to_sym,
                                            serotype: values[:serotype])
        Result.report("#{plan.serotype.name} by #{plan.serotype.route}",
                      ["Cargo: #{plan.cargo_length} bp of " \
                       "#{RbBioLab::Delivery::Aav::CARGO_LIMIT}",
                       "Strategy: #{plan.strategy} in #{plan.vector_count} vector(s)"],
                      notes: plan.warnings + plan.notes)
      end

      # +lnp+: the lipid composition, as molar ratios.
      def run_lnp(_document, values)
        formulation = RbBioLab::Delivery::Lnp.compose(
          (values[:tissue] || "liver").to_sym,
          payload: (values[:lnp_payload] || "mrna_sgrna").to_sym
        )
        rows = formulation.molar_ratio.map { |role, percent| [role, format("%.1f %%", percent)] }
        Result.table("#{formulation.size_nm} nm, given by #{formulation.route}",
                     %w[LIPID MOLAR], rows,
                     notes: ["N/P ratio #{formulation.np_ratio}"] +
                            formulation.warnings + formulation.notes)
      end

      # +gold+: the particle layer by layer, with the published study behind
      # it, and an animal dose only where a species was named.
      def run_gold(_document, values)
        formulation = RbBioLab::Delivery::Gold.compose((values[:tissue] || "muscle").to_sym,
                                                       donor: (values[:donor] || "ssodn").to_sym)
        lines = formulation.layers.map { |layer| "#{layer.order}. #{layer.name} — #{layer.purpose}" }
        lines << "Route: #{formulation.route} (#{formulation.reference})"
        if formulation.reported_percent
          lines << "Reported: #{formulation.reported_percent} % HDR in #{formulation.model}"
        end
        lines += gold_dose(values) if values[:species]
        Result.report("CRISPR-Gold for #{values[:tissue] || "muscle"}", lines,
                      notes: formulation.warnings + formulation.notes)
      end

      # The animal dose lines of the gold window. A human species never gets
      # this far: Delivery::Gold refuses it, and the refusal is the answer.
      def gold_dose(values)
        weight = values[:weight] || 0.02
        dose = RbBioLab::Delivery::Gold.animal_dose(values[:species], weight_kg: weight)
        ["Dose: #{dose[:cas9_mg_per_kg]} mg/kg Cas9 = #{dose[:cas9_mg]} mg for " \
         "#{weight} kg, #{dose[:route]}", dose[:note]]
      end

      # +vector+: what an integrating vector risks in these cells, and what to
      # watch for afterwards.
      def run_integrating(_document, values)
        assessment = RbBioLab::Delivery::Integrating.assess(
          values[:vector].to_sym, cell_type: values[:cell_type].to_sym,
                                  copy_number: values[:copies]
        )
        Result.report("#{assessment.vector.label}: #{assessment.level} risk",
                      assessment.monitoring.map { |line| "Monitor: #{line}" },
                      notes: assessment.warnings + assessment.notes)
      end

      # +electroporation+: how much ribonucleoprotein an ex-vivo reaction
      # takes. These are cells in a cuvette, not a person.
      def run_electroporation(_document, values)
        plan = RbBioLab::Delivery::Dose.electroporation(values[:cell_type].to_sym,
                                                        cells: values[:cell_count] || 1_000_000,
                                                        intent: values[:intent])
        Result.report("#{plan.cells} #{plan.cell_type}",
                      ["Protein: #{plan.protein_pmol} pmol",
                       "Guide: #{plan.guide_pmol} pmol (#{plan.ratio}× the protein)",
                       "Reaction: #{plan.volume_ul} µl, #{plan.programme}"],
                      notes: plan.warnings + plan.notes)
      end

      # +animal+: the systemic dose a published study of this species used,
      # scaled to one animal's weight and never between species.
      #
      # A human species is refused by Delivery::Animal, and the window shows
      # the refusal. RbBioLab AI does not calculate a dose for a person.
      def run_animal_dose(_document, values)
        study = RbBioLab::Delivery::Animal.vector_dose(values[:species].to_sym,
                                                       vector: values[:serotype] || "AAV8",
                                                       weight_kg: values[:weight],
                                                       level: values[:level] || "mid",
                                                       intent: values[:intent])
        Result.report("#{study.species}, #{study.weight_kg} kg",
                      ["Dose: #{study.label} by #{study.route}",
                       "Total: #{format("%.2e", study.total_vg)} vg for this animal"],
                      notes: study.warnings + study.notes)
      end

      # +biodistribution+: where a vector went in a published study, or the
      # share of the user's own measurements per tissue. No quantitative
      # tissue value of ours goes in either answer.
      def run_biodistribution(_document, values)
        species = (values[:species] || "mouse").to_sym
        return measured_tissues(values, species) if values[:tissues]

        report = RbBioLab::Delivery::Biodistribution.report(
          values[:serotype] || "AAV8", route: (values[:administration] || "intravenous").to_sym,
                                       species: species
        )
        rows = report.tissues.map { |tissue| [tissue.rank, tissue.name, tissue.note] }
        Result.table("#{report.vector} by #{report.route} in #{report.species}",
                     ["RANK", "TISSUE", "WHAT THE STUDY FOUND"], rows,
                     notes: ["Measured: #{report.measured_what}, #{report.time_point}",
                             "Source: #{report.reference}"] + report.notes + report.caveats)
      end

      # The user's own measurements, handed back with their denominator.
      def measured_tissues(values, species)
        result = RbBioLab::Delivery::Biodistribution.measured(values[:tissues], species: species)
        rows = result[:shares].map { |tissue, share| [tissue, format("%.1f %%", share * 100)] }
        Result.table("#{result[:total]} #{result[:unit]} over " \
                     "#{result[:sampled].length} tissue(s)",
                     %w[TISSUE SHARE], rows, notes: result[:notes])
      end

      # +legal+: the path a somatic design travels in this jurisdiction. It is
      # a map of the statutes, not legal advice, and says so on every answer.
      def run_regulatory_path(document, values)
        design = { gene: values[:gene] || document[:gene] || "the target gene",
                   context: (values[:cell_type] || document[:cell_type] || "hspc").to_sym }
        path = RbBioLab::Safety::Jurisdiction.path(values[:jurisdiction] || "pl", design: design)
        lines = path.steps.map do |step|
          "#{step.order}. #{step.body} — #{step.what} (#{step.instrument})"
        end
        lines += path.blocks.map { |block| "Blocked by #{block[:instrument]}: #{block[:text]}" }
        Result.report("#{path.label}: #{path.scope}", lines, notes: path.notes)
      end
    end
  end
end
