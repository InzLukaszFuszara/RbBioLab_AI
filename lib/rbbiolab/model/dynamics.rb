# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require_relative "../errors"
require_relative "../model"
require "fileutils"

require_relative "structure"

module RbBioLab
  module Model
    # The hand-off to a molecular-dynamics engine.
    #
    #   files = RbBioLab::Model::Dynamics.prepare(structure, engine: :gromacs,
    #                                             directory: "run")
    #
    # **RbBioLab AI does not run molecular dynamics.** A trajectory needs a force
    # field, a solvated box, an equilibration protocol and hours of GPU time, and
    # a Ruby application pretending otherwise would produce numbers no one should
    # trust. What this module does is prepare the input a real engine needs: the
    # coordinates it will read, a run configuration with the parameters written
    # out, and a note saying which engine must run them and which force field was
    # assumed. The files are written and nothing is simulated.
    module Dynamics
      # The engines RbBioLab AI writes input for.
      ENGINES = {
        gromacs: { label: "GROMACS", coordinates: "system.pdb", control: "md.mdp",
                   force_field: "amber14sb with OL15 for nucleic acids",
                   command: "gmx grompp -f md.mdp -c system.pdb -p topol.top -o md.tpr && " \
                            "gmx mdrun -deffnm md",
                   note: "GROMACS needs a topology as well: build it with pdb2gmx " \
                         "against the force field above before grompp." },
        openmm: { label: "OpenMM", coordinates: "system.pdb", control: "run.py",
                  force_field: "amber14-all.xml with amber14/tip3p.xml",
                  command: "python run.py",
                  note: "OpenMM builds the topology from the PDB, so the run script " \
                        "below is enough once the structure has no gaps." }
      }.freeze

      # Default simulation length, in nanoseconds.
      DEFAULT_LENGTH = 100

      # Default temperature, in kelvin.
      DEFAULT_TEMPERATURE = 310

      # What was written, and what still has to happen.
      Handoff = Struct.new(:engine, :directory, :files, :parameters, :notes, :warnings,
                           keyword_init: true) do
        # The paths written, relative to the directory.
        def names = files.keys

        # Nothing was simulated, and this says so in one place.
        def simulated? = false
      end

      module_function

      # :call-seq:
      #   prepare(structure, engine:, directory:, length: DEFAULT_LENGTH) -> handoff
      #
      # Writes the input files for +engine+ into +directory+ and returns what was
      # written. Raises for an engine RbBioLab AI does not write input for.
      def prepare(structure, engine:, directory:, length: DEFAULT_LENGTH,
                  temperature: DEFAULT_TEMPERATURE)
        entry = ENGINES.fetch(engine.to_sym) do
          raise UnknownComponentError,
                "no molecular-dynamics input writer for #{engine.inspect}; " \
                "known engines: #{ENGINES.keys.join(", ")}"
        end
        parameters = { length_ns: length, temperature_k: temperature,
                       force_field: entry[:force_field], steps: (length * 500_000) }
        files = { entry[:coordinates] => pdb_text(structure),
                  entry[:control] => control_text(engine.to_sym, parameters),
                  "README.md" => readme_text(entry, parameters) }
        write(directory, files)
        Handoff.new(engine: engine.to_sym, directory: directory, files: files,
                    parameters: parameters, notes: notes_for(entry, structure, parameters),
                    warnings: warnings_for(structure))
      end

      # Writes each file, creating the directory.
      def write(directory, files)
        FileUtils.mkdir_p(directory)
        files.each { |name, body| File.write(File.join(directory, name), body) }
      end

      # The structure back as PDB coordinates, which both engines read.
      def pdb_text(structure)
        lines = structure.atoms.map do |atom|
          format("ATOM  %5d %-4s %3s %1s%4d    %8.3f%8.3f%8.3f%6.2f%6.2f          %2s",
                 atom.serial, atom.name, atom.residue_name, atom.chain, atom.residue_number,
                 atom.x, atom.y, atom.z, atom.occupancy, atom.temperature, atom.element)
        end
        "#{(["REMARK   written by RbBioLab AI for a molecular-dynamics run"] + lines + ["END"]).join("\n")}\n"
      end

      # The engine's run configuration.
      def control_text(engine, parameters)
        engine == :gromacs ? mdp_text(parameters) : openmm_text(parameters)
      end

      # A GROMACS .mdp file.
      def mdp_text(parameters)
        <<~MDP
          ; written by RbBioLab AI; review every line before running
          integrator      = md
          dt              = 0.002
          nsteps          = #{parameters[:steps]}      ; #{parameters[:length_ns]} ns
          tcoupl          = V-rescale
          ref_t           = #{parameters[:temperature_k]}
          tau_t           = 0.1
          pcoupl          = Parrinello-Rahman
          ref_p           = 1.0
          constraints     = h-bonds
          cutoff-scheme   = Verlet
          coulombtype     = PME
          rcoulomb        = 1.0
          rvdw            = 1.0
          nstxout-compressed = 5000
        MDP
      end

      # An OpenMM run script.
      def openmm_text(parameters)
        <<~PYTHON
          # written by RbBioLab AI; review before running
          from openmm.app import PDBFile, ForceField, Simulation, PME, HBonds, DCDReporter
          from openmm import LangevinMiddleIntegrator, unit

          pdb = PDBFile("system.pdb")
          forcefield = ForceField("amber14-all.xml", "amber14/tip3p.xml")
          system = forcefield.createSystem(pdb.topology, nonbondedMethod=PME,
                                           nonbondedCutoff=1.0 * unit.nanometer,
                                           constraints=HBonds)
          integrator = LangevinMiddleIntegrator(#{parameters[:temperature_k]} * unit.kelvin,
                                                1 / unit.picosecond,
                                                0.002 * unit.picoseconds)
          simulation = Simulation(pdb.topology, system, integrator)
          simulation.context.setPositions(pdb.positions)
          simulation.minimizeEnergy()
          simulation.reporters.append(DCDReporter("md.dcd", 5000))
          simulation.step(#{parameters[:steps]})  # #{parameters[:length_ns]} ns
        PYTHON
      end

      # The note that travels with the files.
      def readme_text(entry, parameters)
        <<~TEXT
          # Molecular-dynamics input written by RbBioLab AI

          **Nothing has been simulated.** These are input files for #{entry[:label]};
          running them is a separate job on separate hardware.

          * Engine: #{entry[:label]}
          * Force field assumed: #{parameters[:force_field]}
          * Length: #{parameters[:length_ns]} ns at #{parameters[:temperature_k]} K
            (#{parameters[:steps]} steps of 2 fs)

          Run with:

          ```sh
          #{entry[:command]}
          ```

          #{entry[:note]}

          The coordinates came straight from the structure RbBioLab AI read: no
          solvation, no ions and no equilibration have been applied, and gaps in
          the chain have not been modelled. Check all three before running.
        TEXT
      end

      # What was prepared.
      def notes_for(entry, structure, parameters)
        ["Input written for #{entry[:label]}; RbBioLab AI did not simulate anything.",
         "#{structure.atoms.length} atom(s) written as coordinates.",
         "Force field assumed: #{parameters[:force_field]}.",
         "Run it with: #{entry[:command]}"]
      end

      # What the files still need before they will run.
      def warnings_for(structure)
        list = ["the system is not solvated, has no ions and has not been equilibrated; " \
                "those steps are the engine's, not this tool's"]
        gaps = chain_gaps(structure)
        if gaps.positive?
          list << "#{gaps} gap(s) in the residue numbering: a missing loop has to be modelled " \
                  "before a simulation means anything"
        end
        if structure.mean_confidence && structure.mean_confidence < 70
          list << "this is a predicted model with mean confidence #{structure.mean_confidence}; " \
                  "simulating an uncertain fold produces a confident-looking trajectory of it"
        end
        list
      end

      # How many breaks there are in the residue numbering.
      def chain_gaps(structure)
        structure.chains.sum do |id|
          numbers = structure.chain(id).map(&:number).sort
          numbers.each_cons(2).count { |first, second| second - first > 1 }
        end
      end
    end
  end
end
