# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require_relative "form"
require_relative "result"

module RbBioLab
  module Gui
    # The windows of the Model tab: the structure reader, the complex, the
    # viewer, hybridisation, folding, the minimum-free-energy structure,
    # secondary structure from coordinates, the dynamics hand-off and the
    # kinetics run.
    #
    # Three things these windows say that a prettier window would leave out:
    #
    # * **A fold's absolute ΔG is not a measurement.** The stacking terms are
    #   measured; the loop penalties are the project's own. Every fold carries
    #   that line, from `Model::Folding`.
    # * **Nothing is simulated here.** The dynamics window writes the input
    #   files an engine needs and says, in the answer, that no simulation was
    #   run.
    # * **Kinetics refuses a human species**, as `Model::Kinetics` does, and
    #   the window shows the refusal.
    module ModelWindows
      # What each command asks for, and whether it can run without it.
      ASKS = {
        fetch_structure: { keys: %i[file pdb uniprot offline], required: [] },
        complex: { keys: %i[file pdb spacer], required: [] },
        viewer: { keys: %i[file pdb mode output], required: [] },
        hybridisation: { keys: %i[spacer], required: %i[spacer] },
        folding: { keys: %i[spacer], required: %i[spacer] },
        mfe: { keys: %i[spacer], required: [] },
        ensemble: { keys: %i[spacer], required: [] },
        opening: { keys: %i[spacer open_from open_length], required: [] },
        secondary: { keys: %i[file pdb], required: [] },
        dynamics: { keys: %i[file pdb engine length output], required: [] },
        kinetics: { keys: %i[species vector weight], required: %i[species] }
      }.freeze

      module_function

      # Whether this module runs a command.
      def runs?(id) = ASKS.key?(id.to_sym)

      # What the window says is running while a command runs.
      def label(id) = id.to_s.tr("_", " ").capitalize

      # Fetching a structure goes to the network and a secondary-structure
      # assignment walks every residue, so both leave the main loop. The rest
      # answer at once.
      def long?(id, _document) = %i[fetch_structure secondary dynamics].include?(id.to_sym)

      # The form a command's window shows, prefilled from what is open.
      def form(id, document)
        asks = ASKS.fetch(id.to_sym)
        form = Form.new(id.to_sym, asks[:keys], required: asks[:required])
        asks[:keys].each do |key|
          value = document[key]
          form.set(key, value) unless value.nil?
        end
        form
      end

      # :call-seq:
      #   ModelWindows.run(id, document, values) -> Result
      #
      # Carries out a command with what the form holds. A refusal — kinetics
      # for a person — is shown as a refusal.
      def run(id, document, values, token = nil)
        send("run_#{id}", document, values, token)
      rescue SafetyRefusal => e
        Result.refusal("Refused: #{label(id)}", e.reasons)
      end

      # The structure a window works on, kept on the document so the next
      # window does not fetch it again.
      def structure(document, values, token = nil)
        return document.structure if document.structure && values[:file].nil? && values[:pdb].nil?

        model = read_structure(values, token)
        document.structure = model
      end

      # A local file, a PDB entry or an AlphaFold model. Going to the network
      # is the only thing here that needs the user to be online, and the
      # window says which of the three it did.
      def read_structure(values, token = nil)
        return RbBioLab::Model::Structure.read(values[:file]) if values[:file]

        token&.check!
        text = if values[:pdb]
                 RbBioLab::Data::Rcsb.new.structure(values[:pdb])
               elsif values[:uniprot]
                 RbBioLab::Data::AlphaFold.new.structure(values[:uniprot])
               else
                 raise Error, "open a structure file, or give a PDB id or a UniProt accession"
               end
        RbBioLab::Model::Structure.parse(text, id: values[:pdb] || values[:uniprot])
      end

      # +structure+: what is in the model, chain by chain.
      def run_fetch_structure(document, values, token = nil)
        model = structure(document, values, token)
        lines = ["Chains: #{model.chains.join(", ")}",
                 "#{model.residues.length} residue(s), #{model.atoms.length} atom(s)"]
        lines << "Nucleic chains: #{model.nucleic_chains.join(", ")}" if model.nucleic_chains.any?
        lines << "Mean confidence: #{model.mean_confidence}" if model.source == :mmcif
        Result.report("#{model.id} — #{model.title}", lines, notes: model.notes)
      end

      # +complex+: which chain is which, and whether this Cas9 can still cut.
      def run_complex(document, values, token = nil)
        assembly = RbBioLab::Model::Complex.assemble(structure(document, values, token),
                                                     spacer: values[:spacer])
        lines = ["Protein: chain #{assembly.protein_chain}",
                 "Guide: chain #{assembly.guide_chain}",
                 "DNA: target #{assembly.target_chain}, " \
                 "non-target #{assembly.non_target_chain}",
                 "Interface: #{assembly.interface_size} protein residue(s) in contact",
                 if assembly.catalytic_intact?
                   "Catalytic residues: wild type"
                 else
                   "Catalytic " \
                     "residues: mutated — a dead or nickase Cas9"
                 end]
        lines += assembly.pam_contacts.map do |_number, entry|
          "PAM #{entry[:label]}: #{entry[:present] ? "present" : "not in this model"}"
        end
        Result.report("Complex in #{assembly.protein_chain}", lines,
                      notes: assembly.warnings + assembly.notes)
      end

      # +view+: the structure drawn to a PNG, with the legend that says what
      # the colours mean and who drew it.
      def run_viewer(document, values, token = nil)
        model = structure(document, values, token)
        mode = (values[:mode] || :chains).to_sym
        path = values[:output] || "structure.png"
        File.binwrite(path, RbBioLab::Render::MolecularView.png(model, mode: mode))
        Result.report("#{model.residues.length} residue(s) drawn as a #{mode} view",
                      RbBioLab::Render::MolecularView.legend(model, mode: mode),
                      notes: ["Wrote #{path}",
                              "Drawn by the CPU rasteriser behind Render::Vulkan."])
      end

      # +duplex+: the guide:target heteroduplex, on the RNA:DNA table. A
      # DNA:DNA table, which a primer calculator uses, is wrong here by
      # several kcal/mol, so the window says which one it used.
      def run_hybridisation(_document, values, _token = nil)
        spacer = values[:spacer].to_s.upcase
        energy = RbBioLab::Model::Energetics.hybridisation(spacer)
        Result.report("#{energy} kcal/mol at 37 °C",
                      ["Spacer: #{spacer}",
                       "As an RNA:DNA heteroduplex"],
                      notes: ["Nearest-neighbour parameters from Sugimoto et al. 1995; a " \
                              "DNA:DNA table, as a primer calculator uses, is wrong here by " \
                              "several kcal/mol."])
      end

      # +folding+: the most stable hairpin a guide can make with itself.
      def run_folding(_document, values, _token = nil)
        folding = RbBioLab::Model::Energetics.fold(values[:spacer].to_s.upcase)
        lines = if folding.folded?
                  hairpin = folding.hairpin
                  ["#{hairpin.pairs} pair(s), #{hairpin.loop_length} base loop, " \
                   "#{hairpin.energy} kcal/mol"]
                else
                  ["No hairpin in this guide"]
                end
        Result.sequence(folding.folded? ? "Hairpin found" : "No hairpin",
                        folding.sequence.to_s,
                        notes: lines + folding.warnings + folding.notes)
      end

      # +mfe+: the minimum-free-energy structure, drawn under its sequence so
      # a pair lines up with the bases it joins.
      def run_mfe(document, values, _token = nil)
        bases = values[:spacer] || document.sequence&.data ||
                raise(Error, "give a sequence, or open one: Home ▸ Open FASTA")
        fold = RbBioLab::Model::Folding.mfe(bases)
        Result.sequence("#{fold.energy} kcal/mol, #{fold.pair_count} pair(s)",
                        "#{fold.sequence}\n#{fold.structure}",
                        notes: fold.notes + fold.limits)
      end

      # +ensemble+: every structure this RNA takes, weighted, rather than the
      # single best one. The centroid is drawn under the sequence and the pairs
      # the ensemble is confident about are listed with their probability.
      def run_ensemble(document, values, _token = nil)
        bases = sequence_for(document, values)
        pairing = RbBioLab::Model::Ensemble.pairing(bases)
        rows = pairing.confident.first(12).map do |(left, right), probability|
          ["#{left + 1}-#{right + 1}",
           "#{pairing.sequence[left]}#{pairing.sequence[right]}", probability.round(3)]
        end
        Result.table("#{pairing.ensemble_energy} kcal/mol over the ensemble, best " \
                     "structure #{pairing.mfe_energy} taken #{ensemble_share(pairing)}",
                     %w[PAIR BASES PROBABILITY], rows,
                     notes: ensemble_lines(pairing) + pairing.notes + pairing.limits)
      end

      # How much of the ensemble takes the best structure, as a percentage.
      def ensemble_share(pairing) = "#{(pairing.mfe_frequency * 100).round(1)}%"

      # The sequence and the centroid, lined up under each other.
      def ensemble_lines(pairing)
        ["Sequence  #{pairing.sequence}",
         "Centroid  #{RbBioLab::Model::Ensemble.dot_bracket(pairing.sequence.length,
                                                            pairing.centroid)}"]
      end

      # +opening+: what it costs to hold a window of the RNA unpaired, which is
      # the accessibility an incoming strand has to pay for.
      def run_opening(document, values, _token = nil)
        bases = sequence_for(document, values)
        from = (values[:open_from] || 1).to_i - 1
        length = (values[:open_length] || 8).to_i
        opening = RbBioLab::Model::Ensemble.opening(bases, from: from, length: length)
        Result.sequence(opening_title(opening),
                        "#{opening.sequence}\n#{opening_marks(opening)}",
                        notes: opening.notes + opening.limits)
      end

      # What the opening window cost, as a title.
      def opening_title(opening)
        return "Window #{opening.window.join("-")} is open in no structure of this model" if
          opening.energy.nil?

        "#{opening.energy} kcal/mol to open window #{opening.window.join("-")}"
      end

      # The window marked under the sequence it belongs to.
      def opening_marks(opening)
        marks = Array.new(opening.sequence.length, " ")
        (opening.from...(opening.from + opening.length)).each { |index| marks[index] = "^" }
        marks.join
      end

      # The RNA a window works on: what was typed, or the open sequence.
      def sequence_for(document, values)
        values[:spacer] || document.sequence&.data ||
          raise(Error, "give a sequence, or open one: Home ▸ Open FASTA")
      end

      # +secondary+: the assignment worked out from the coordinates, with how
      # far it agrees with what the depositor recorded.
      def run_secondary(document, values, token = nil)
        model = structure(document, values, token)
        assignment = RbBioLab::Model::SecondaryStructure.assign(model)
        rows = assignment.segments.map do |segment|
          [segment.chain, segment.code, "#{segment.from}-#{segment.to}", segment.span]
        end
        Result.table("Helix #{assignment.fraction(:helix)}, strand " \
                     "#{assignment.fraction(:strand)} of residues",
                     %w[CHAIN CODE RESIDUES SPAN], rows,
                     notes: agreement_notes(model, assignment) +
                            ["Basis: #{assignment.basis}"] + assignment.limits)
      end

      # How far the assignment agrees with the depositor's own records. A
      # method that agreed with nothing would be a method to distrust.
      def agreement_notes(model, assignment)
        %i[helix strand].filter_map do |kind|
          agreement = RbBioLab::Model::SecondaryStructure.agreement(model, assignment, kind: kind)
          next if agreement.recorded.zero? && agreement.assigned.zero?

          "#{kind}: #{agreement.recorded} recorded, #{agreement.assigned} assigned, " \
            "#{agreement.both} shared (#{format("%.2f", agreement.fraction)})"
        end
      end

      # +dynamics+: the input files an engine needs. Nothing is simulated, and
      # the answer says so rather than leaving it to be assumed.
      def run_dynamics(document, values, token = nil)
        handoff = RbBioLab::Model::Dynamics.prepare(
          structure(document, values, token), engine: (values[:engine] || :gromacs).to_sym,
                                              directory: values[:output] || "md",
                                              length: values[:length] ||
                                                      RbBioLab::Model::Dynamics::DEFAULT_LENGTH
        )
        Result.report("#{handoff.engine}: #{handoff.names.length} input file(s)",
                      ["Wrote #{handoff.names.join(", ")} in #{handoff.directory}",
                       "Simulated: nothing. These are input files for #{handoff.engine} to run."],
                      notes: handoff.warnings + handoff.notes)
      end

      # +kinetics+: when to sample an animal study. A person is refused here
      # as everywhere else: a time course for a human is the shape of a human
      # dose.
      def run_kinetics(_document, values, _token = nil)
        run = RbBioLab::Model::Kinetics.simulate(values[:species].to_sym,
                                                 vector: (values[:vector] || "AAV8").to_sym,
                                                 weight_kg: values[:weight])
        rows = run.points.map do |point|
          [point.label, percent(point.vector_fraction), percent(point.expression_fraction)]
        end
        Result.table("#{run.species}, #{format("%.1e", run.total_vg)} vg total",
                     %w[TIMEPOINT VECTOR PRODUCT], rows,
                     notes: ["Half-life #{run.half_life_h} h in blood"] +
                            run.warnings + run.notes)
      end

      # A fraction as a percentage, to two places.
      def percent(value) = "#{(value * 100).round(2)} %"
    end
  end
end
