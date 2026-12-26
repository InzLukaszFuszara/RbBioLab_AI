# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

# Miniature structures for the modelling scenarios.
#
# They are written here rather than committed as files, so the scenarios
# describe what the code does with coordinates and not what one entry of the
# Protein Data Bank happens to contain.

# One PDB ATOM line.
def atom_line(serial, name, residue, place, position, temperature: 80.0)
  chain, number = place
  format("ATOM  %5d  %-3s %3s %1s%4d    %8.3f%8.3f%8.3f  1.00 %5.2f           C",
         serial, name, residue, chain, number, position[0], position[1], position[2], temperature)
end

# A protein chain beside a DNA chain.
def mixed_structure_text
  lines = ["HELIX    1   1 ALA A    1  ALA A    5  1"]
  lines += (1..5).map { |index| atom_line(index, "CA", "ALA", ["A", index], [index * 3.0, 10.0, 10.0]) }
  lines += (1..4).map { |index| atom_line(10 + index, "P", "DA", ["C", index], [index * 3.0, 13.0, 10.0]) }
  lines.join("\n")
end

# A predicted model, whose B-factor column holds pLDDT.
def predicted_structure_text
  (1..4).map do |index|
    atom_line(index, "CA", "LYS", ["A", index], [index * 3.8, 10.0, 10.0], temperature: 95.0 - index)
  end.join("\n")
end

# A protein, a guide and two DNA strands.
def complex_structure_text
  lines = [[10, "ASP"], [840, "HIS"], [1333, "ARG"],
           [1335, "ARG"]].each_with_index.map do |(number, name), index|
    atom_line(index + 1, "CA", name, ["A", number], [10.0 + index, 10.0, 10.0])
  end
  lines += (1..4).map { |index| atom_line(100 + index, "P", "G", ["B", index], [11.0, 11.0, 10.0 + index]) }
  %w[C D].each_with_index do |chain, offset|
    lines += (1..5).map do |index|
      atom_line(200 + (offset * 10) + index, "P", "DA", [chain, index], [12.0, 11.5, 10.0 + index])
    end
  end
  lines.join("\n")
end
