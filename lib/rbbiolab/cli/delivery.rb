# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

module RbBioLab
  class CLI
    # The commands of the delivery layer: +payload+, +aav+, +lnp+, +vector+
    # and +electroporation+.
    module Delivery
      private

      # +payload+: what the editor is made of and what that costs.
      def command_payload(options)
        plan = RbBioLab::Delivery::Payload.build(options[:payload] || "rnp",
                                                 nuclease: options[:nuclease],
                                                 cargo_length: options[:cargo])
        @out.puts("FORMAT      #{plan.format.label}")
        @out.puts("PERSISTENCE #{plan.persistence}")
        @out.puts("ONSET       #{plan.format.onset}")
        @out.puts("INTEGRATION #{plan.format.integration_risk}")
        plan.guide_modifications.each { |entry| @out.puts("CHEMISTRY   #{entry.label}") }
        plan.warnings.each { |warning| @out.puts("WARNING     #{warning}") }
        plan.notes.each { |note| @out.puts("NOTE        #{note}") }
      end

      # +aav+: serotype, packaging and strategy for a cargo.
      def command_aav(options)
        tissue = options[:tissue] or raise Error, "give --tissue"
        plan = RbBioLab::Delivery::Aav.plan(options[:cargo] || 0, tissue: tissue.to_sym,
                                                                  serotype: options[:serotype])
        @out.puts("SEROTYPE    #{plan.serotype.name} (#{plan.serotype.route})")
        @out.puts("CARGO       #{plan.cargo_length} bp, limit #{RbBioLab::Delivery::Aav::CARGO_LIMIT}")
        @out.puts("STRATEGY    #{plan.strategy} in #{plan.vector_count} vector(s)")
        plan.warnings.each { |warning| @out.puts("WARNING     #{warning}") }
        plan.notes.each { |note| @out.puts("NOTE        #{note}") }
      end

      # +lnp+: the lipid composition for a target.
      def command_lnp(options)
        target = options[:tissue] || "liver"
        formulation = RbBioLab::Delivery::Lnp.compose(target.to_sym,
                                                      payload: (options[:lnp_payload] || "mrna_sgrna").to_sym)
        formulation.molar_ratio.each do |role, percent|
          @out.puts(format("LIPID       %-12s %5.1f %%", role, percent))
        end
        @out.puts("N/P         #{formulation.np_ratio}")
        @out.puts("SIZE        #{formulation.size_nm} nm, given by #{formulation.route}")
        formulation.warnings.each { |warning| @out.puts("WARNING     #{warning}") }
        formulation.notes.each { |note| @out.puts("NOTE        #{note}") }
      end

      # +gold+: a CRISPR-Gold particle for a tissue, and the dose a published
      # animal study used.
      def command_gold(options)
        formulation = RbBioLab::Delivery::Gold.compose(
          (options[:tissue] || "muscle").to_sym, donor: (options[:donor] || "ssodn").to_sym
        )
        formulation.layers.each do |layer|
          @out.puts(format("LAYER     %d %-26s %s", layer.order, layer.name, layer.purpose))
        end
        @out.puts("ROUTE       #{formulation.route} (#{formulation.reference})")
        if formulation.reported_percent
          @out.puts("REPORTED    #{formulation.reported_percent} % HDR in #{formulation.model}")
        end
        print_gold_dose(options) if options[:species]
        formulation.warnings.each { |warning| @out.puts("WARNING     #{warning}") }
        formulation.notes.each { |note| @out.puts("NOTE        #{note}") }
      end

      # +legal+: the regulatory path for a somatic design in a jurisdiction.
      def command_legal(options)
        path = RbBioLab::Safety::Jurisdiction.path(
          options[:jurisdiction] || "pl", design: design_from(options)
        )
        @out.puts("JURISDICTION #{path.label}")
        @out.puts("SCOPE       #{path.scope}")
        path.steps.each { |step| @out.puts(format("STEP      %d %s", step.order, step_line(step))) }
        path.blocks.each { |block| @out.puts("BLOCKED     #{block[:instrument]}: #{block[:text]}") }
        @out.puts("GMO         #{gold_note(options)}") if options[:tissue]
        path.notes.each { |note| @out.puts("NOTE        #{note}") }
      end

      # The animal dose line of +gold+.
      def print_gold_dose(options)
        dose = RbBioLab::Delivery::Gold.animal_dose(options[:species],
                                                    weight_kg: options[:weight] || 0.02)
        @out.puts("DOSE        #{dose[:cas9_mg_per_kg]} mg/kg Cas9 = " \
                  "#{dose[:cas9_mg]} mg for #{options[:weight] || 0.02} kg, #{dose[:route]}")
        @out.puts("NOTE        #{dose[:note]}")
      end

      # One line of the regulatory path.
      def step_line(step) = "#{step.body} — #{step.what} (#{step.instrument})"

      # What a CRISPR-Gold particle changes about the GMO step.
      def gold_note(options)
        RbBioLab::Safety::Jurisdiction.non_viral_note(
          RbBioLab::Delivery::Gold.compose((options[:tissue] || "muscle").to_sym)
        )
      end

      # +vector+: what an integrating vector risks in these cells.
      def command_vector(options)
        name = options[:vector] or raise Error, "give --vector"
        cell_type = options[:cell_type] or raise Error, "give --cell-type"
        assessment = RbBioLab::Delivery::Integrating.assess(name.to_sym, cell_type: cell_type.to_sym,
                                                                         copy_number: options[:copies])
        @out.puts("VECTOR      #{assessment.vector.label}")
        @out.puts("RISK        #{assessment.level}")
        assessment.monitoring.each { |line| @out.puts("MONITOR     #{line}") }
        assessment.warnings.each { |warning| @out.puts("WARNING     #{warning}") }
        assessment.notes.each { |note| @out.puts("NOTE        #{note}") }
      end

      # +animal+: the systemic vector dose a study of this species used.
      def command_animal(options)
        species = options[:species] or raise Error, "give --species"
        study = RbBioLab::Delivery::Animal.vector_dose(species.to_sym,
                                                       vector: options[:serotype] || "AAV8",
                                                       weight_kg: options[:weight],
                                                       level: options[:level] || "mid",
                                                       intent: options[:intent])
        @out.puts("SPECIES     #{study.species}, #{study.weight_kg} kg")
        @out.puts("DOSE        #{study.label} by #{study.route}")
        @out.puts("TOTAL       #{format("%.2e", study.total_vg)} vg for this animal")
        study.warnings.each { |warning| @out.puts("WARNING     #{warning}") }
        study.notes.each { |note| @out.puts("NOTE        #{note}") }
      end

      # +biodistribution+: where a vector went in a published animal study, and
      # the share of your own measurements per tissue where you give them.
      def command_biodistribution(options)
        species = (options[:species] || "mouse").to_sym
        return print_measured_tissues(options, species) if options[:tissues]

        report = RbBioLab::Delivery::Biodistribution.report(
          options[:serotype] || "AAV8", route: (options[:administration] || "intravenous").to_sym,
                                        species: species
        )
        @out.puts("VECTOR      #{report.vector} by #{report.route} in #{report.species}")
        @out.puts("MEASURED    #{report.measured_what}, #{report.time_point}")
        report.tissues.each { |t| @out.puts("TISSUE      #{t.rank}: #{t.name} — #{t.note}") }
        @out.puts("SOURCE      #{report.reference}")
        (report.notes + report.caveats).each { |note| @out.puts("NOTE        #{note}") }
      end

      # The shares of the measurements given as --tissues NAME=VALUE pairs.
      def print_measured_tissues(options, species)
        result = RbBioLab::Delivery::Biodistribution.measured(options[:tissues], species: species)
        @out.puts("TOTAL       #{result[:total]} #{result[:unit]} over " \
                  "#{result[:sampled].length} tissue(s)")
        result[:shares].each do |tissue, share|
          @out.puts(format("SHARE       %-24s %.1f%%", tissue, share * 100))
        end
        result[:notes].each { |note| @out.puts("NOTE        #{note}") }
      end

      # +electroporation+: how much ribonucleoprotein for an ex-vivo reaction.
      def command_electroporation(options)
        cell_type = options[:cell_type] or raise Error, "give --cell-type"
        plan = RbBioLab::Delivery::Dose.electroporation(cell_type.to_sym,
                                                        cells: options[:cell_count] || 1_000_000,
                                                        intent: options[:intent])
        @out.puts("CELLS       #{plan.cells} #{plan.cell_type}")
        @out.puts("PROTEIN     #{plan.protein_pmol} pmol")
        @out.puts("GUIDE       #{plan.guide_pmol} pmol (#{plan.ratio}× the protein)")
        @out.puts("REACTION    #{plan.volume_ul} µl, #{plan.programme}")
        plan.warnings.each { |warning| @out.puts("WARNING     #{warning}") }
        plan.notes.each { |note| @out.puts("NOTE        #{note}") }
      end
    end
  end
end
