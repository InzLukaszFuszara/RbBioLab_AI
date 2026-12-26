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
                                                      payload: (options[:payload] || "mrna_sgrna").to_sym)
        formulation.molar_ratio.each do |role, percent|
          @out.puts(format("LIPID       %-12s %5.1f %%", role, percent))
        end
        @out.puts("N/P         #{formulation.np_ratio}")
        @out.puts("SIZE        #{formulation.size_nm} nm, given by #{formulation.route}")
        formulation.warnings.each { |warning| @out.puts("WARNING     #{warning}") }
        formulation.notes.each { |note| @out.puts("NOTE        #{note}") }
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

      # +electroporation+: how much ribonucleoprotein for an ex-vivo reaction.
      def command_electroporation(options)
        cell_type = options[:cell_type] or raise Error, "give --cell-type"
        plan = RbBioLab::Delivery::Dose.electroporation(cell_type.to_sym,
                                                        cells: options[:cells] || 1_000_000,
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
