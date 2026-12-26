# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require_relative "../errors"
require_relative "../model"

module RbBioLab
  module Model
    # A macromolecular structure, read from PDB or mmCIF.
    #
    #   structure = RbBioLab::Model::Structure.parse(File.read("4oo8.pdb"))
    #   structure.chains                # => ["A", "B", "C"]
    #   structure.residue("A", 10).name # => "ARG"
    #
    # Only the coordinates are read: atoms, residues, chains and the per-atom
    # B-factor or confidence. Secondary structure is taken from the file's own
    # HELIX and SHEET records where it has them and is not computed, because a
    # DSSP-style assignment from coordinates alone is a separate piece of work
    # and a guess at it would be invisible in the output.
    module Structure
      # One atom.
      Atom = Struct.new(:serial, :name, :element, :residue_name, :chain_id, :residue_number,
                        :x, :y, :z, :occupancy, :temperature, keyword_init: true) do
        # The chain this atom belongs to. The struct member is +chain_id+,
        # because a +chain+ member would shadow Struct#chain.
        def chain = chain_id

        # The atom's position, as three numbers.
        def position = [x, y, z]

        # The distance to another atom, in ångströms.
        def distance_to(other)
          Math.sqrt(((x - other.x)**2) + ((y - other.y)**2) + ((z - other.z)**2))
        end

        # Whether this is a backbone atom of a protein residue.
        def backbone? = %w[N CA C O].include?(name)

        # AlphaFold writes its per-residue confidence in the B-factor column, so
        # for a predicted model this is pLDDT rather than a temperature factor.
        def confidence = temperature
      end

      # One residue: its atoms, in the order the file gave them.
      Residue = Struct.new(:name, :chain_id, :number, :atoms, keyword_init: true) do
        # The chain this residue belongs to, under the name the rest of the
        # project uses.
        def chain = chain_id

        # The alpha carbon, which is what a distance between residues is measured
        # from.
        def alpha_carbon = atoms.find { |atom| atom.name == "CA" }

        # The mean confidence or temperature over the residue's atoms.
        def confidence
          return nil if atoms.empty?

          (atoms.sum { |atom| atom.temperature.to_f } / atoms.length).round(2)
        end

        # Whether this residue is a nucleotide rather than an amino acid.
        def nucleotide? = %w[DA DC DG DT A C G U].include?(name)
      end

      # A whole structure.
      Model = Struct.new(:id, :title, :atoms, :residues, :helices, :sheets, :source, :notes,
                         keyword_init: true) do
        # The chain identifiers, in the order they appear.
        def chains = residues.map(&:chain).uniq

        # The residues of one chain.
        def chain(id) = residues.select { |residue| residue.chain == id }

        # One residue by chain and number.
        def residue(chain_id, number)
          chain(chain_id).find { |residue| residue.number == number } ||
            raise(UnknownComponentError, "no residue #{number} in chain #{chain_id}")
        end

        # Chains made of nucleotides rather than amino acids.
        def nucleic_chains
          chains.select { |id| chain(id).count(&:nucleotide?) > chain(id).length / 2 }
        end

        # The box the structure occupies, as two corners.
        def bounds
          xs = atoms.map(&:x)
          ys = atoms.map(&:y)
          zs = atoms.map(&:z)
          [[xs.min, ys.min, zs.min], [xs.max, ys.max, zs.max]]
        end

        # The mean per-residue confidence, which only means something for a
        # predicted model.
        def mean_confidence
          values = residues.filter_map(&:confidence)
          return nil if values.empty?

          (values.sum / values.length).round(2)
        end

        # Residues of +chain_id+ within +radius+ ångströms of any atom of
        # +other_chain+: the interface between two chains.
        def contacts(chain_id, other_chain, radius: 4.0)
          others = chain(other_chain).flat_map(&:atoms)
          chain(chain_id).select do |residue|
            residue.atoms.any? { |atom| others.any? { |other| atom.distance_to(other) <= radius } }
          end
        end
      end

      module_function

      # :call-seq:
      #   read(path) -> model
      #
      # Reads a PDB or mmCIF file, choosing the parser by what the file holds
      # rather than by its name.
      def read(path)
        parse(File.read(path), id: File.basename(path, ".*"))
      end

      # :call-seq:
      #   parse(text, id: nil) -> model
      #
      # Parses PDB or mmCIF text. Raises FormatError when neither parser finds
      # any atom, rather than returning an empty structure that looks valid.
      def parse(text, id: nil)
        model = text.include?("_atom_site.") ? parse_cif(text, id) : parse_pdb(text, id)
        raise FormatError, "no atoms in this file: it is neither PDB nor mmCIF" if model.atoms.empty?

        model
      end

      # Parses the fixed-column PDB format.
      def parse_pdb(text, id)
        atoms = []
        helices = []
        sheets = []
        title = nil
        text.each_line do |line|
          case line[0, 6]
          when "ATOM  ", "HETATM" then atoms << pdb_atom(line)
          when "HELIX " then helices << line[15, 25].to_s.strip
          when "SHEET " then sheets << line[21, 25].to_s.strip
          when "TITLE " then title = [title, line[10..].to_s.strip].compact.join(" ")
          when "HEADER" then id ||= line[62, 4].to_s.strip
          end
        end
        build(id, title, atoms, [helices, sheets], :pdb)
      end

      # One atom from a PDB ATOM or HETATM line, by column.
      def pdb_atom(line)
        Atom.new(serial: line[6, 5].to_i, name: line[12, 4].to_s.strip,
                 residue_name: line[17, 3].to_s.strip, chain_id: line[21, 1].to_s.strip,
                 residue_number: line[22, 4].to_i, x: line[30, 8].to_f, y: line[38, 8].to_f,
                 z: line[46, 8].to_f, occupancy: line[54, 6].to_f, temperature: line[60, 6].to_f,
                 element: line[76, 2].to_s.strip)
      end

      # Parses the mmCIF atom_site loop, which is what RCSB now serves by
      # default and what AlphaFold writes.
      def parse_cif(text, id)
        lines = text.each_line.map(&:chomp)
        columns = cif_columns(lines)
        atoms = lines.filter_map do |line|
          next unless line.start_with?("ATOM ", "HETATM")

          cif_atom(line.split(/\s+/), columns)
        end
        build(id || cif_value(lines, "_entry.id"), cif_value(lines, "_struct.title"), atoms, [[], []], :mmcif)
      end

      # The atom_site column names, in the order the loop declares them.
      def cif_columns(lines)
        lines.filter_map do |line|
          line.strip.delete_prefix("_atom_site.") if line.strip.start_with?("_atom_site.")
        end
             .each_with_index.to_h
      end

      # One atom from a split mmCIF row.
      def cif_atom(fields, columns)
        at = ->(name) { fields[columns[name]] if columns.key?(name) }
        Atom.new(serial: at.call("id").to_i, name: at.call("label_atom_id").to_s.delete('"'),
                 residue_name: at.call("label_comp_id").to_s,
                 chain_id: (at.call("auth_asym_id") || at.call("label_asym_id")).to_s,
                 residue_number: (at.call("auth_seq_id") || at.call("label_seq_id")).to_i,
                 x: at.call("Cartn_x").to_f, y: at.call("Cartn_y").to_f, z: at.call("Cartn_z").to_f,
                 occupancy: at.call("occupancy").to_f, temperature: at.call("B_iso_or_equiv").to_f,
                 element: at.call("type_symbol").to_s)
      end

      # A single-value mmCIF item.
      def cif_value(lines, key)
        line = lines.find { |entry| entry.strip.start_with?("#{key} ") }
        return nil if line.nil?

        line.split(/\s+/, 2).last.to_s.strip.delete('"')
      end

      # Groups atoms into residues and builds the model.
      def build(id, title, atoms, records, source)
        helices, sheets = records
        residues = atoms.group_by { |atom| [atom.chain, atom.residue_number] }
                        .map do |(chain, number), group|
          Residue.new(name: group.first.residue_name, chain_id: chain, number: number, atoms: group)
        end
        Model.new(id: id, title: title, atoms: atoms, residues: residues, helices: helices,
                  sheets: sheets, source: source, notes: notes_for(source, atoms, helices))
      end

      # What was read, and what was not.
      def notes_for(source, atoms, helices)
        notes = ["Read #{atoms.length} atom(s) from #{source == :pdb ? "PDB" : "mmCIF"} coordinates."]
        notes << if helices.empty?
                   "No secondary structure records in the file; RbBioLab AI does not " \
                     "compute an assignment from coordinates."
                 else
                   "#{helices.length} helix record(s) taken from the file."
                 end
        notes
      end
    end
  end
end
