# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require_relative "../errors"
require_relative "structure"

module RbBioLab
  module Model
    # Secondary structure worked out from the coordinates, in this project's
    # own code.
    #
    #   assignment = RbBioLab::Model::SecondaryStructure.assign(structure)
    #   assignment.code_for("A", 165)   # :H
    #   assignment.segments             # helices and strands, with their ends
    #   assignment.agreement(structure) # how it compares with the depositor's records
    #
    # Until this version a file without HELIX and SHEET records simply had no
    # secondary structure in RbBioLab AI, and the reader said so. The usual way
    # to fill that gap is to call DSSP. DSSP 4 is BSD-2-Clause, so the licence
    # was never the obstacle; the obstacle is that it is an external C++ binary
    # that an AppImage or an MSVC build would have to carry and keep in step.
    #
    # So the assignment is done here instead, from the published method rather
    # than from anyone's code: the electrostatic hydrogen-bond energy of Kabsch
    # and Sander (1983, Biopolymers 22:2577),
    #
    #   E = 0.084 * (1/r(ON) + 1/r(CH) - 1/r(OH) - 1/r(CN)) * 332 kcal/mol
    #
    # with a bond counted below -0.5 kcal/mol, the backbone amide hydrogen
    # placed along the preceding residue's carbonyl, and the turn and bridge
    # patterns read off the resulting bond map.
    #
    # What it does not reproduce: DSSP's bend and chirality codes (S and the
    # sign of the virtual torsion), its handling of chain breaks by distance,
    # and its priority rules in the few places where a residue could take two
    # codes. Those are refinements of a pattern this module already reports, so
    # an assignment here is close to DSSP's but is not DSSP's, and
    # +agreement+ exists so that a reader can see the difference on their own
    # structure rather than take that sentence on trust.
    module SecondaryStructure
      # Kabsch and Sander's coupling constant, 0.42 * 0.20 * 332 kcal/mol/A.
      COUPLING = 27.888

      # A hydrogen bond is counted below this energy, in kcal/mol.
      CUTOFF = -0.5

      # Nitrogen to hydrogen distance used when the amide hydrogen is placed.
      NH_LENGTH = 1.0

      # The codes this module assigns, and what each means.
      CODES = {
        H: "alpha-helix: 4-turns repeating",
        G: "3-10 helix: 3-turns repeating",
        I: "pi-helix: 5-turns repeating",
        E: "extended strand in a beta-ladder",
        B: "isolated beta-bridge",
        T: "hydrogen-bonded turn, not part of a helix",
        C: "coil"
      }.freeze

      # The helical codes, longest-period first, as DSSP prioritises them.
      HELIX_TURNS = { H: 4, G: 3, I: 5 }.freeze

      # One residue's assignment.
      Residue = Struct.new(:chain_id, :number, :name, :code, :meaning, keyword_init: true) do
        # The chain this residue belongs to.
        def chain = chain_id

        # True for any of the helical codes.
        def helix? = %i[H G I].include?(code)

        # True for a strand or an isolated bridge.
        def strand? = %i[E B].include?(code)
      end

      # A run of one code.
      Segment = Struct.new(:chain_id, :code, :from, :to, :span, keyword_init: true) do
        # The chain this segment lies in.
        def chain = chain_id
      end

      # The whole assignment.
      Assignment = Struct.new(:residues, :segments, :bonds, :basis, :limits,
                              keyword_init: true) do
        # The code of one residue, or +nil+ where the chain has no such residue.
        def code_for(chain, number)
          residues.find { |item| item.chain == chain && item.number == number }&.code
        end

        # The share of residues in a helix, strand or bridge.
        def fraction(kind)
          return 0.0 if residues.empty?

          matched = residues.count { |item| kind == :helix ? item.helix? : item.strand? }
          (matched.to_f / residues.length).round(4)
        end

        # The codes as one string per chain, in residue order.
        def strings
          residues.group_by(&:chain).transform_values { |list| list.map(&:code).join }
        end
      end

      # What a comparison with the file's own records found.
      Agreement = Struct.new(:recorded, :assigned, :both, :only_recorded, :only_assigned,
                             :fraction, :note, keyword_init: true)

      module_function

      # :call-seq:
      #   SecondaryStructure.assign(structure) -> assignment
      #
      # Assigns secondary structure from the coordinates. Raises Error for a
      # structure with no backbone atoms to work from — a nucleic-acid-only
      # file or a CA-trace model is not assigned a protein fold it cannot
      # support.
      def assign(structure)
        backbones = backbones_of(structure)
        raise Error, "no protein backbone in this structure to assign from" if backbones.empty?

        bonds = hydrogen_bonds(backbones)
        codes = codes_for(backbones, bonds)
        residues = backbones.each_with_index.map { |atom, index| residue_of(atom, codes[index]) }
        Assignment.new(residues: residues, segments: segments_of(residues), bonds: bonds,
                       basis: BASIS, limits: LIMITS).freeze
      end

      # :call-seq:
      #   SecondaryStructure.agreement(structure, assignment = nil, kind: :helix) -> agreement
      #
      # Compares the assignment with the HELIX records the depositor put in the
      # file, or with its SHEET records for <tt>kind: :strand</tt>. It is a
      # comparison, not a score: where they differ, the file's record is a
      # person's judgement at deposition and this is a calculation from the
      # coordinates, and either can be the better answer.
      def agreement(structure, assignment = nil, kind: :helix)
        assignment ||= assign(structure)
        recorded = recorded_numbers(structure, kind)
        assigned = assignment.residues.select { |item| item.send(:"#{kind}?") }
                             .to_set(&:number)
        both = recorded & assigned
        union = recorded | assigned
        Agreement.new(recorded: recorded.length, assigned: assigned.length, both: both.length,
                      only_recorded: (recorded - assigned).length,
                      only_assigned: (assigned - recorded).length,
                      fraction: union.empty? ? 0.0 : (both.length.to_f / union.length).round(4),
                      note: AGREEMENT_NOTE).freeze
      end

      # How the assignment was made, printed with every report.
      BASIS = "Kabsch and Sander 1983 (Biopolymers 22:2577) hydrogen-bond energy, " \
              "implemented in RbBioLab AI; not DSSP's code and not its output."

      # What this assignment does not do.
      LIMITS = ["Bend (S) and chirality are not assigned.",
                "Where DSSP's priority rules would settle a tie between two codes, " \
                "the longer-period helix wins here.",
                "A model without N, CA, C and O atoms is refused rather than guessed at.",
                "A hydrogen bond is a geometric inference, not an observation: at " \
                "crystallographic resolution the amide hydrogen is not seen and is " \
                "placed by construction."].freeze

      # Said with every comparison.
      AGREEMENT_NOTE = "A difference is not an error on either side: the file's HELIX " \
                       "records are the depositor's judgement, and this is a calculation " \
                       "from the coordinates in the same file."

      # The backbone of every amino-acid residue that carries all four atoms,
      # in chain and residue order.
      def backbones_of(structure)
        structure.residues.reject(&:nucleotide?).filter_map do |residue|
          atoms = %w[N CA C O].to_h { |name| [name, residue.atoms.find { |a| a.name == name }] }
          next if atoms.value?(nil)

          { residue: residue, chain: residue.chain, number: residue.number,
            name: residue.name, atoms: atoms.transform_values(&:position) }
        end
      end

      # Every backbone hydrogen bond, as a set of [donor index, acceptor index].
      def hydrogen_bonds(backbones)
        hydrogens = amide_hydrogens(backbones)
        bonds = Set.new
        backbones.each_index do |donor|
          next if hydrogens[donor].nil?

          backbones.each_index do |acceptor|
            next if same_chain?(backbones, donor, acceptor) && (donor - acceptor).abs < 2
            next unless bonded?(backbones, hydrogens, donor, acceptor)

            bonds << [donor, acceptor]
          end
        end
        bonds.freeze
      end

      # True when the donor's N-H points at the acceptor's C=O closely enough.
      def bonded?(backbones, hydrogens, donor, acceptor)
        energy(backbones[acceptor][:atoms], backbones[donor][:atoms]["N"],
               hydrogens[donor]) < CUTOFF
      end

      # :call-seq:
      #   SecondaryStructure.energy(acceptor_atoms, nitrogen, hydrogen) -> float
      #
      # The Kabsch and Sander electrostatic energy of one candidate bond, in
      # kcal/mol. A pair closer than 0.5 A in any term is reported as strongly
      # bonded rather than allowed to divide by nearly zero.
      def energy(acceptor_atoms, nitrogen, hydrogen)
        oxygen = acceptor_atoms["O"]
        carbon = acceptor_atoms["C"]
        terms = [distance(oxygen, nitrogen), distance(carbon, hydrogen),
                 distance(oxygen, hydrogen), distance(carbon, nitrogen)]
        return -9.9 if terms.any? { |value| value < 0.5 }

        COUPLING * ((1.0 / terms[0]) + (1.0 / terms[1]) - (1.0 / terms[2]) - (1.0 / terms[3]))
      end

      # The amide hydrogen of each residue, placed a bond length from N along
      # the preceding residue's C=O, as DSSP places it. The first residue of a
      # chain, and a residue after a break, has none.
      def amide_hydrogens(backbones)
        backbones.each_with_index.map do |entry, index|
          previous = index.zero? ? nil : backbones[index - 1]
          next nil if previous.nil? || previous[:chain] != entry[:chain]
          next nil if distance(previous[:atoms]["C"], entry[:atoms]["N"]) > 2.5

          direction = unit(subtract(previous[:atoms]["C"], previous[:atoms]["O"]))
          add(entry[:atoms]["N"], scale(direction, NH_LENGTH))
        end
      end

      # The code of every residue, from the turns and bridges in the bond map.
      def codes_for(backbones, bonds)
        codes = Array.new(backbones.length, :C)
        mark_bridges(backbones, bonds, codes)
        mark_turns(backbones, bonds, codes)
        mark_helices(backbones, bonds, codes)
        codes
      end

      # True when two residues belong to the same chain. A bond may cross
      # chains — a beta-sheet between two chains is the ordinary case — but a
      # turn, a helix and a ladder neighbour may not.
      def same_chain?(backbones, left, right)
        return false if left.negative? || right.negative?
        return false if left >= backbones.length || right >= backbones.length

        backbones[left][:chain] == backbones[right][:chain]
      end

      # Helices: two consecutive n-turns starting at i-1 and i put the residues
      # between them in a helix. The longer period is assigned first so that a
      # pi-helix is not reported as three overlapping 3-10 helices.
      def mark_helices(backbones, bonds, codes)
        HELIX_TURNS.sort_by { |_, period| -period }.each do |code, period|
          backbones.each_index do |index|
            next unless turn?(backbones, bonds, index - 1, period) &&
                        turn?(backbones, bonds, index, period)

            (index...(index + period)).each do |position|
              codes[position] = code if position < backbones.length && codes[position] != :E
            end
          end
        end
      end

      # A turn that is not part of a helix is still a turn.
      def mark_turns(backbones, bonds, codes)
        backbones.each_index do |index|
          next unless (3..5).any? { |period| turn?(backbones, bonds, index, period) }

          (index..(index + 1)).each do |position|
            codes[position] = :T if position < backbones.length && codes[position] == :C
          end
        end
      end

      # Bridges and ladders: a residue in two consecutive bridges is in a
      # strand, a residue in one alone is an isolated bridge.
      def mark_bridges(backbones, bonds, codes)
        partners = bridge_partners(backbones, bonds)
        partners.each_key do |index|
          neighbours = [index - 1, index + 1].count do |other|
            partners.key?(other) && same_chain?(backbones, index, other)
          end
          codes[index] = neighbours.positive? ? :E : :B
        end
      end

      # Every residue that forms a beta-bridge, with the residues it bridges to.
      def bridge_partners(backbones, bonds)
        partners = Hash.new { |hash, key| hash[key] = [] }
        (1...(backbones.length - 1)).each do |index|
          (1...(backbones.length - 1)).each do |other|
            next if index == other
            next if same_chain?(backbones, index, other) && (index - other).abs < 3
            next unless parallel?(bonds, index, other) || antiparallel?(bonds, index, other)

            partners[index] << other
          end
        end
        partners
      end

      # The parallel bridge pattern of Kabsch and Sander.
      def parallel?(bonds, index, other)
        (bonds.include?([other, index - 1]) && bonds.include?([index + 1, other])) ||
          (bonds.include?([index, other - 1]) && bonds.include?([other + 1, index]))
      end

      # The antiparallel bridge pattern of Kabsch and Sander.
      def antiparallel?(bonds, index, other)
        (bonds.include?([index, other]) && bonds.include?([other, index])) ||
          (bonds.include?([other + 1, index - 1]) && bonds.include?([index + 1, other - 1]))
      end

      # True when residue +index+ donates an n-turn, both ends in one chain.
      def turn?(backbones, bonds, index, period)
        index >= 0 && same_chain?(backbones, index, index + period) &&
          bonds.include?([index + period, index])
      end

      # One residue of the assignment.
      def residue_of(entry, code)
        Residue.new(chain_id: entry[:chain], number: entry[:number], name: entry[:name],
                    code: code, meaning: CODES.fetch(code)).freeze
      end

      # The runs of each code, coil left out.
      def segments_of(residues)
        runs = residues.chunk_while do |left, right|
          left.chain == right.chain && left.code == right.code &&
            right.number - left.number <= 1
        end
        runs.reject { |run| run.first.code == :C }.map do |run|
          Segment.new(chain_id: run.first.chain, code: run.first.code, from: run.first.number,
                      to: run.last.number, span: run.length).freeze
        end
      end

      # The residue numbers the file's own HELIX or SHEET records cover.
      def recorded_numbers(structure, kind)
        records = kind == :strand ? structure.sheets : structure.helices
        records.each_with_object(Set.new) do |record, numbers|
          first, last = record.scan(/(\d+)/).flatten.map(&:to_i)
          next if first.nil? || last.nil? || last < first

          (first..last).each { |number| numbers << number }
        end
      end

      # Vector helpers. They are here rather than in a geometry class because
      # these four lines are all the geometry this module needs.
      def subtract(left, right) = left.each_with_index.map { |value, i| value - right[i] }

      # The sum of two points.
      def add(left, right) = left.each_with_index.map { |value, i| value + right[i] }

      # A vector multiplied by a scalar.
      def scale(vector, factor) = vector.map { |value| value * factor }

      # The distance between two points.
      def distance(left, right)
        Math.sqrt(subtract(left, right).sum { |value| value * value })
      end

      # A vector of length one in the same direction.
      def unit(vector)
        length = Math.sqrt(vector.sum { |value| value * value })
        length.zero? ? vector : vector.map { |value| value / length }
      end
    end
  end
end
