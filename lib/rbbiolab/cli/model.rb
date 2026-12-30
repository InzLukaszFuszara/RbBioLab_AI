# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

module RbBioLab
  class CLI
    # The commands of the modelling layer: +structure+, +complex+, +duplex+,
    # +folding+, +dynamics+, +kinetics+ and +view+.
    module Model
      private

      # +structure+: fetch or read a structure and describe it.
      def command_structure(options)
        model = structure_from(options)
        @out.puts("STRUCTURE   #{model.id} — #{model.title}")
        @out.puts("CHAINS      #{model.chains.join(", ")} (#{model.residues.length} residues, " \
                  "#{model.atoms.length} atoms)")
        @out.puts("NUCLEIC     #{model.nucleic_chains.join(", ")}") if model.nucleic_chains.any?
        @out.puts("CONFIDENCE  mean #{model.mean_confidence}") if model.source == :mmcif
        model.notes.each { |note| @out.puts("NOTE        #{note}") }
      end

      # +secondary+: secondary structure worked out from the coordinates.
      def command_secondary(options)
        model = structure_from(options)
        assignment = RbBioLab::Model::SecondaryStructure.assign(model)
        assignment.strings.each { |chain, codes| @out.puts("CHAIN #{chain}     #{codes}") }
        assignment.segments.each do |segment|
          @out.puts(format("SEGMENT     %s %s %d-%d (%d residues)", segment.chain,
                           segment.code, segment.from, segment.to, segment.span))
        end
        @out.puts("HELIX       #{assignment.fraction(:helix)} of residues")
        @out.puts("STRAND      #{assignment.fraction(:strand)} of residues")
        print_agreement(model, assignment)
        @out.puts("BASIS       #{assignment.basis}")
        assignment.limits.each { |limit| @out.puts("LIMIT       #{limit}") }
      end

      # How the assignment compares with the depositor's own records.
      def print_agreement(model, assignment)
        %i[helix strand].each do |kind|
          agreement = RbBioLab::Model::SecondaryStructure.agreement(model, assignment, kind: kind)
          next if agreement.recorded.zero? && agreement.assigned.zero?

          @out.puts(format("AGREEMENT   %s: %d recorded, %d assigned, %d shared (%.2f)",
                           kind, agreement.recorded, agreement.assigned, agreement.both,
                           agreement.fraction))
        end
      end

      # +mfe+: the minimum-free-energy structure of an RNA.
      def command_mfe(options)
        sequence = options[:spacer] || sequence_from(options).data
        fold = RbBioLab::Model::Folding.mfe(sequence)
        @out.puts("SEQUENCE    #{fold.sequence}")
        @out.puts("STRUCTURE   #{fold.structure}")
        @out.puts("ENERGY      #{fold.energy} kcal/mol, #{fold.pair_count} pair(s)")
        fold.notes.each { |note| @out.puts("NOTE        #{note}") }
        fold.limits.each { |limit| @out.puts("LIMIT       #{limit}") }
      end

      # +complex+: which chain is which, and where they touch.
      def command_complex(options)
        assembly = RbBioLab::Model::Complex.assemble(structure_from(options), spacer: options[:spacer])
        @out.puts("PROTEIN     chain #{assembly.protein_chain}")
        @out.puts("GUIDE       chain #{assembly.guide_chain}")
        @out.puts("DNA         target #{assembly.target_chain}, non-target #{assembly.non_target_chain}")
        @out.puts("INTERFACE   #{assembly.interface_size} protein residue(s) in contact")
        assembly.pam_contacts.each do |number, entry|
          @out.puts("PAM         #{entry[:label]} #{entry[:present] ? "present" : "not in this model"}")
          next unless number
        end
        catalytic = assembly.catalytic_intact? ? "wild type" : "mutated: a dead or nickase Cas9"
        @out.puts("CATALYTIC   #{catalytic}")
        assembly.warnings.each { |warning| @out.puts("WARNING     #{warning}") }
        assembly.notes.each { |note| @out.puts("NOTE        #{note}") }
      end

      # +duplex+: the guide:target heteroduplex energy.
      def command_duplex(options)
        spacer = options[:spacer] or raise Error, "give --spacer"
        energy = RbBioLab::Model::Energetics.hybridisation(spacer)
        @out.puts("SPACER      #{spacer.upcase}")
        @out.puts("DUPLEX      #{energy} kcal/mol as an RNA:DNA heteroduplex at 37 °C")
        @out.puts("NOTE        Nearest-neighbour parameters from Sugimoto et al. 1995; a DNA:DNA " \
                  "table, as a primer calculator uses, is wrong here by several kcal/mol.")
      end

      # +ensemble+: the structures an RNA folds into, not only the best one.
      def command_ensemble(options)
        sequence = options[:spacer] || sequence_from(options).data
        pairing = RbBioLab::Model::Ensemble.pairing(sequence)
        @out.puts("SEQUENCE    #{pairing.sequence}")
        @out.puts("CENTROID    #{RbBioLab::Model::Ensemble.dot_bracket(pairing.sequence.length,
                                                                       pairing.centroid)}")
        @out.puts("ENSEMBLE    #{pairing.ensemble_energy} kcal/mol " \
                  "(best structure #{pairing.mfe_energy}, spread #{pairing.spread})")
        @out.puts("FREQUENCY   #{pairing.mfe_frequency} of the ensemble takes the best structure")
        print_pairs(pairing)
        pairing.notes.each { |note| @out.puts("NOTE        #{note}") }
        pairing.limits.each { |limit| @out.puts("LIMIT       #{limit}") }
      end

      # The pairs the ensemble is confident about, and the most open bases.
      def print_pairs(pairing)
        pairing.confident.first(10).each do |(left, right), probability|
          @out.puts(format("PAIR        %d-%d %s%s %.3f", left + 1, right + 1,
                           pairing.sequence[left], pairing.sequence[right], probability))
        end
        open = pairing.unpaired.each_with_index.sort_by { |value, _| -value }.first(5)
        open.each do |value, index|
          @out.puts(format("OPEN        base %d %s %.3f unpaired", index + 1,
                           pairing.sequence[index], value))
        end
      end

      # +opening+: what it costs to hold a window of the RNA unpaired.
      def command_opening(options)
        sequence = options[:spacer] || sequence_from(options).data
        from = (options[:open_from] || 1).to_i - 1
        opening = RbBioLab::Model::Ensemble.opening(sequence, from: from,
                                                              length: options[:open_length].to_i)
        @out.puts("SEQUENCE    #{opening.sequence}")
        @out.puts("WINDOW      #{opening.window.join("-")} " \
                  "(#{opening.sequence[opening.from, opening.length]})")
        @out.puts("OPEN        #{opening.probability} of the ensemble")
        @out.puts("ENERGY      #{opening_cost(opening)}")
        opening.notes.each { |note| @out.puts("NOTE        #{note}") }
        opening.limits.each { |limit| @out.puts("LIMIT       #{limit}") }
      end

      # What opening the window cost, or that nothing in this model leaves it
      # open at all.
      def opening_cost(opening)
        return "no structure in this model leaves the window open" if opening.energy.nil?

        "#{opening.energy} kcal/mol to open"
      end

      # +folding+: the most stable hairpin in a guide.
      def command_folding(options)
        spacer = options[:spacer] or raise Error, "give --spacer"
        folding = RbBioLab::Model::Energetics.fold(spacer)
        @out.puts("SEQUENCE    #{folding.sequence}")
        if folding.folded?
          hairpin = folding.hairpin
          @out.puts("HAIRPIN     #{hairpin.pairs} pair(s), #{hairpin.loop_length} base loop, " \
                    "#{hairpin.energy} kcal/mol")
        else
          @out.puts("HAIRPIN     none")
        end
        folding.warnings.each { |warning| @out.puts("WARNING     #{warning}") }
        folding.notes.each { |note| @out.puts("NOTE        #{note}") }
      end

      # +dynamics+: write the input a molecular-dynamics engine needs.
      def command_dynamics(options)
        handoff = RbBioLab::Model::Dynamics.prepare(
          structure_from(options), engine: (options[:engine] || :gromacs).to_sym,
                                   directory: options[:output] || "md",
                                   length: options[:length] || RbBioLab::Model::Dynamics::DEFAULT_LENGTH
        )
        @out.puts("ENGINE      #{handoff.engine}")
        @out.puts("WROTE       #{handoff.names.join(", ")} in #{handoff.directory}")
        @out.puts("SIMULATED   nothing — these are input files")
        handoff.warnings.each { |warning| @out.puts("WARNING     #{warning}") }
        handoff.notes.each { |note| @out.puts("NOTE        #{note}") }
      end

      # +kinetics+: when to sample an animal study.
      def command_kinetics(options)
        species = options[:species] or raise Error, "give --species"
        run = RbBioLab::Model::Kinetics.simulate(species.to_sym,
                                                 vector: (options[:vector] || "AAV8").to_sym,
                                                 weight_kg: options[:weight])
        @out.puts("ANIMAL      #{run.species}, #{format("%.1e", run.total_vg)} vg total")
        @out.puts("CLEARANCE   half-life #{run.half_life_h} h in blood")
        run.points.each do |point|
          @out.puts(format("TIMEPOINT   %-8s vector %6.2f %%  product %6.2f %%", point.label,
                           point.vector_fraction * 100, point.expression_fraction * 100))
        end
        run.warnings.each { |warning| @out.puts("WARNING     #{warning}") }
        run.notes.each { |note| @out.puts("NOTE        #{note}") }
      end

      # +view+: draw the structure to a PNG.
      def command_view(options)
        model = structure_from(options)
        mode = (options[:mode] || :chains).to_sym
        path = options[:output] || "structure.png"
        File.binwrite(path, RbBioLab::Render::MolecularView.png(model, mode: mode))
        @out.puts("WROTE       #{path}, #{model.residues.length} residue(s) as a #{mode} view")
        RbBioLab::Render::MolecularView.legend(model, mode: mode).each { |line| @out.puts("LEGEND      #{line}") }
        @out.puts("NOTE        Drawn by the CPU rasteriser behind Render::Vulkan.")
      end

      # The structure a command works on: a local file, a PDB id or a UniProt
      # accession.
      def structure_from(options)
        return RbBioLab::Model::Structure.read(options[:file]) if options[:file]

        text = if options[:pdb]
                 RbBioLab::Data::Rcsb.new.structure(options[:pdb])
               elsif options[:uniprot]
                 RbBioLab::Data::AlphaFold.new.structure(options[:uniprot])
               else
                 raise Error, "give --file, --pdb or --uniprot"
               end
        RbBioLab::Model::Structure.parse(text, id: options[:pdb] || options[:uniprot])
      end
    end
  end
end
