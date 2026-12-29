# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require_relative "../errors"
require_relative "../model"
require_relative "structure"

module RbBioLab
  module Model
    # The Cas9–guide–DNA complex: which chain is which, where the guide sits,
    # and which protein residues touch the target.
    #
    #   complex = RbBioLab::Model::Complex.assemble(structure, spacer: guide.spacer)
    #   complex.pam_contacts     # the residues that read the PAM
    #
    # RbBioLab AI does **not** build a complex from nothing. It reads a solved or
    # predicted structure, identifies the protein, the guide RNA and the two DNA
    # strands by their composition, and measures the interface. Threading a new
    # guide onto the structure changes the sequence shown, not the coordinates,
    # and the model says so: a different spacer in the same backbone is the same
    # geometry with different letters, which is useful for reasoning about
    # contacts and useless for predicting affinity.
    module Complex
      # Residues within this many ångströms are counted as in contact.
      CONTACT_RADIUS = 4.0

      # The residues of SpCas9 that read the PAM, from Anders et al. 2014,
      # Nature 513:569.
      PAM_READERS = { 1333 => "R1333", 1335 => "R1335", 1337 => "S1337" }.freeze

      # The residues that cut: the RuvC and HNH catalytic centres of SpCas9.
      CATALYTIC = { 10 => "D10 (RuvC)", 762 => "E762 (RuvC)", 840 => "H840 (HNH)",
                    854 => "N854 (RuvC)", 863 => "N863 (RuvC)", 986 => "D986 (RuvC)" }.freeze

      # What the structure is made of and where the pieces meet.
      Assembly = Struct.new(:structure, :protein_chain, :guide_chain, :target_chain,
                            :non_target_chain, :spacer, :interface, :pam_contacts,
                            :catalytic_residues, :notes, :warnings, keyword_init: true) do
        # How many protein residues touch the nucleic acid.
        def interface_size = interface.length

        # Whether the structure holds everything a cutting complex needs.
        def complete? = [protein_chain, guide_chain, target_chain].none?(&:nil?)

        # Whether the catalytic residues are the wild-type ones, which is what
        # tells a nuclease structure from a dead-Cas9 one.
        def catalytic_intact?
          catalytic_residues.none? { |_, residue| residue[:mutated] }
        end
      end

      module_function

      # :call-seq:
      #   assemble(structure, spacer: nil) -> assembly
      #
      # Works out which chain is the protein, which the guide and which the two
      # DNA strands, then measures the interface between them.
      def assemble(structure, spacer: nil)
        chains = classify(structure)
        guide = chains[:rna].first
        target, non_target = chains[:dna]
        protein = chains[:protein].first
        Assembly.new(structure: structure, protein_chain: protein, guide_chain: guide,
                     target_chain: target, non_target_chain: non_target, spacer: spacer,
                     interface: interface_for(structure, protein, [guide, target, non_target]),
                     pam_contacts: named_residues(structure, protein, PAM_READERS),
                     catalytic_residues: named_residues(structure, protein, CATALYTIC),
                     notes: notes_for(structure, chains, spacer),
                     warnings: warnings_for(structure, chains, spacer))
      end

      # Sorts the chains into protein, RNA and DNA by what their residues are.
      def classify(structure)
        groups = { protein: [], rna: [], dna: [] }
        structure.chains.each { |id| groups[kind_of_chain(structure.chain(id))] << id }
        groups[:dna] = groups[:dna].sort_by { |id| -structure.chain(id).length }
        groups
      end

      # Whether a chain is protein, RNA or DNA.
      def kind_of_chain(residues)
        names = residues.map(&:name)
        return :dna if names.count { |name| name.start_with?("D") && name.length == 2 } > names.length / 2
        return :rna if names.count { |name| %w[A C G U].include?(name) } > names.length / 2

        :protein
      end

      # The protein residues in contact with any of the nucleic-acid chains.
      def interface_for(structure, protein, nucleic)
        return [] if protein.nil?

        nucleic.compact.flat_map do |chain|
          structure.contacts(protein, chain, radius: CONTACT_RADIUS)
        end.uniq(&:number)
      end

      # The named residues of a catalogue that the structure actually holds, and
      # whether each is the residue the catalogue expects.
      def named_residues(structure, protein, catalogue)
        return {} if protein.nil?

        catalogue.to_h do |number, label|
          residue = structure.chain(protein).find { |entry| entry.number == number }
          [number, { label: label, present: !residue.nil?, name: residue&.name,
                     mutated: residue && !label.start_with?(one_letter(residue.name)) }]
        end
      end

      # The one-letter code of an amino acid, for checking a catalogue entry.
      def one_letter(name)
        { "ALA" => "A", "ARG" => "R", "ASN" => "N", "ASP" => "D", "CYS" => "C", "GLN" => "Q",
          "GLU" => "E", "GLY" => "G", "HIS" => "H", "ILE" => "I", "LEU" => "L", "LYS" => "K",
          "MET" => "M", "PHE" => "F", "PRO" => "P", "SER" => "S", "THR" => "T", "TRP" => "W",
          "TYR" => "Y", "VAL" => "V" }.fetch(name, "?")
      end

      # What the structure is.
      def notes_for(structure, chains, spacer)
        notes = ["#{chains[:protein].length} protein chain(s), #{chains[:rna].length} RNA chain(s), " \
                 "#{chains[:dna].length} DNA chain(s)."]
        notes << "Structure #{structure.id || "unnamed"} read from #{structure.source}."
        if spacer
          notes << "Spacer #{spacer} is shown against this backbone: the coordinates are the " \
                   "structure's own, so this is the same geometry with different letters and " \
                   "says nothing about how tightly that guide binds."
        end
        notes << "PAM-reading residues from Anders et al. 2014, Nature 513:569."
        notes
      end

      # What the assembly does not support.
      def warnings_for(structure, chains, spacer)
        list = []
        list << "no RNA chain in this structure, so it is not a guide-loaded complex" if
          chains[:rna].empty?
        if chains[:dna].length < 2
          list << "fewer than two DNA chains, so the target and non-target strands cannot both " \
                  "be measured"
        end
        if structure.mean_confidence && structure.mean_confidence < 70
          list << "mean per-residue confidence is #{structure.mean_confidence}, which for a " \
                  "predicted model means the fold is uncertain; do not measure contacts on it"
        end
        list << "a spacer was given without a guide chain to place it against" if
          spacer && chains[:rna].empty?
        list
      end
    end
  end
end
