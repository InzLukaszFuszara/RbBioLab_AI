# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require "tmpdir"
RSpec.describe RbBioLab::Model::Structure do
  let(:pdb) do
    <<~PDB
      HEADER    HYDROLASE                               01-JAN-00   1ABC
      TITLE     A TEST STRUCTURE
      HELIX    1   1 ARG A   10  GLU A   15  1
      ATOM      1  N   ARG A  10      11.104  13.207  10.000  1.00 85.50           N
      ATOM      2  CA  ARG A  10      12.000  14.000  10.500  1.00 86.00           C
      ATOM      3  C   ARG A  10      13.000  14.500  11.000  1.00 84.00           C
      ATOM      4  CA  GLU A  11      16.000  14.000  10.500  1.00 70.00           C
      ATOM      5  CA  DA  B   1      13.500  14.600  11.200  1.00 60.00           C
    PDB
  end

  let(:cif) do
    <<~CIF
      data_AF-P01308-F1
      _entry.id AF-P01308-F1
      _struct.title "Insulin"
      loop_
      _atom_site.group_PDB
      _atom_site.id
      _atom_site.type_symbol
      _atom_site.label_atom_id
      _atom_site.label_comp_id
      _atom_site.label_asym_id
      _atom_site.label_seq_id
      _atom_site.Cartn_x
      _atom_site.Cartn_y
      _atom_site.Cartn_z
      _atom_site.occupancy
      _atom_site.B_iso_or_equiv
      _atom_site.auth_seq_id
      _atom_site.auth_asym_id
      ATOM 1 N N MET A 1 10.0 11.0 12.0 1.00 92.5 1 A
      ATOM 2 C CA MET A 1 11.0 11.5 12.5 1.00 93.1 1 A
      ATOM 3 C CA LYS A 2 13.0 12.0 13.0 1.00 48.0 2 A
    CIF
  end

  it "reads atoms, residues and chains from a PDB file" do
    model = described_class.parse(pdb)
    expect(model.id).to eq("1ABC")
    expect(model.title).to eq("A TEST STRUCTURE")
    expect(model.chains).to eq(%w[A B])
    expect(model.residue("A", 10).name).to eq("ARG")
  end

  it "reads an mmCIF atom_site loop, which is what AlphaFold writes" do
    model = described_class.parse(cif)
    expect(model.source).to eq(:mmcif)
    expect(model.id).to eq("AF-P01308-F1")
    expect(model.atoms.first.element).to eq("N")
  end

  it "reports the per-residue confidence of a predicted model" do
    model = described_class.parse(cif)
    expect(model.residue("A", 1).confidence).to eq(92.8)
    expect(model.mean_confidence).to eq(70.4)
  end

  it "tells a nucleic-acid chain from a protein one" do
    expect(described_class.parse(pdb).nucleic_chains).to eq(["B"])
  end

  it "measures the interface between two chains" do
    contacts = described_class.parse(pdb).contacts("A", "B", radius: 4.0)
    expect(contacts.map(&:number)).to include(10)
  end

  it "takes secondary structure from the file and does not compute it" do
    expect(described_class.parse(pdb).helices.length).to eq(1)
    expect(described_class.parse(cif).notes.join).to match(/does not compute an assignment/)
  end

  it "refuses a file with no atoms rather than returning an empty structure" do
    expect { described_class.parse("HEADER    NOTHING\n") }
      .to raise_error(RbBioLab::FormatError, /neither PDB nor mmCIF/)
  end

  it "names the residue it does not have" do
    expect { described_class.parse(pdb).residue("A", 99) }
      .to raise_error(RbBioLab::UnknownComponentError, /no residue 99 in chain A/)
  end
end

RSpec.describe RbBioLab::Model::Energetics do
  it "uses the RNA:DNA table for a guide against its target" do
    expect(described_class.hybridisation("GTAACGGCAGACTTCTCCTC")).to be_within(0.01).of(-24.58)
  end

  it "reads T as U, so a spacer can be given as DNA or RNA" do
    expect(described_class.hybridisation("ACGT")).to eq(described_class.hybridisation("ACGU"))
  end

  it "makes a GC-rich duplex more stable than an AT-rich one of the same length" do
    expect(described_class.hybridisation("GCGCGCGCGCGCGCGCGCGC"))
      .to be < described_class.hybridisation("ATATATATATATATATATAT")
  end

  it "finds the most stable hairpin in a guide and says how stable it is" do
    folding = described_class.fold("GGGGCCCCAAAGGGGCCCC")
    expect(folding).to be_folded
    expect(folding.hairpin.pairs).to be >= 4
    expect(folding.energy).to be < 0
  end

  it "reports no hairpin where none can close" do
    folding = described_class.fold("AAAAAAAAAAAAAAAAAAAA")
    expect(folding).not_to be_folded
    expect(folding.notes.join).to match(/No hairpin can close/)
  end

  it "warns when a guide folds tightly enough to compete with its target" do
    expect(described_class.fold("GGGGCCCCAAAGGGGCCCC").warnings.first)
      .to match(/competes with the target duplex/)
  end

  it "says plainly that this is one hairpin and not an ensemble energy" do
    expect(described_class.fold("GGGGCCCCAAAGGGGCCCC").notes.last)
      .to match(/does not compute a partition function/)
  end

  it "refuses a duplex of one base and a base it has no parameter for" do
    expect { described_class.hybridisation("A") }
      .to raise_error(RbBioLab::SequenceError, /at least two bases/)
    expect { described_class.hybridisation("ANCG") }
      .to raise_error(RbBioLab::SequenceError, /no heteroduplex parameter/)
  end
end

RSpec.describe RbBioLab::Model::Complex do
  # A miniature complex: a protein chain, an RNA guide and two DNA strands.
  def structure_for(protein: true, rna: true, dna: 2)
    lines = []
    lines += protein_lines if protein
    lines += rna_lines if rna
    lines += dna_lines(dna)
    RbBioLab::Model::Structure.parse(lines.join("\n"), id: "mini")
  end

  def protein_lines
    [[10, "ASP"], [840, "HIS"], [1333, "ARG"], [1335, "ARG"]].each_with_index.map do |(number, name), index|
      atom_line(index + 1, "CA", name, ["A", number], [10.0 + index, 10.0, 10.0])
    end
  end

  def rna_lines
    (1..4).map { |index| atom_line(100 + index, "P", "G", ["B", index], [11.0, 11.0, 11.0 + index]) }
  end

  def dna_lines(count)
    (0...count).flat_map do |chain|
      (1..5).map do |index|
        atom_line(200 + (chain * 10) + index, "P", "DA", [%w[C D][chain], index],
                  [12.0, 11.5, 10.0 + index])
      end
    end
  end

  def atom_line(serial, name, residue, place, position)
    chain, number = place
    format("ATOM  %5d  %-3s %3s %1s%4d    %8.3f%8.3f%8.3f  1.00 80.00           C",
           serial, name, residue, chain, number, position[0], position[1], position[2])
  end

  it "sorts the chains into protein, guide and the two DNA strands" do
    assembly = described_class.assemble(structure_for)
    expect(assembly.protein_chain).to eq("A")
    expect(assembly.guide_chain).to eq("B")
    expect([assembly.target_chain, assembly.non_target_chain]).to eq(%w[C D])
    expect(assembly).to be_complete
  end

  it "measures the protein residues in contact with the nucleic acid" do
    expect(described_class.assemble(structure_for).interface_size).to be_positive
  end

  it "names the PAM-reading residues the structure holds" do
    contacts = described_class.assemble(structure_for).pam_contacts
    expect(contacts[1333][:label]).to eq("R1333")
    expect(contacts[1333][:present]).to be(true)
    expect(contacts[1337][:present]).to be(false)
  end

  it "tells a nuclease from a dead or nickase Cas9 by its catalytic residues" do
    expect(described_class.assemble(structure_for)).to be_catalytic_intact
  end

  it "says when there is no guide chain, so it is not a loaded complex" do
    assembly = described_class.assemble(structure_for(rna: false))
    expect(assembly).not_to be_complete
    expect(assembly.warnings.first).to match(/not a guide-loaded complex/)
  end

  it "says when only one DNA strand is present" do
    expect(described_class.assemble(structure_for(dna: 1)).warnings.join)
      .to match(/target and non-target strands cannot both be measured/)
  end

  it "says that threading a spacer changes the letters and not the geometry" do
    assembly = described_class.assemble(structure_for, spacer: "GTAACGGCAGACTTCTCCTC")
    expect(assembly.notes.join).to match(/same geometry with different letters/)
  end
end

RSpec.describe RbBioLab::Model::Dynamics do
  let(:structure) do
    lines = (1..5).map do |index|
      format("ATOM  %5d  CA  ALA A%4d    %8.3f%8.3f%8.3f  1.00 80.00           C",
             index, index, index * 3.8, 10.0, 10.0)
    end
    RbBioLab::Model::Structure.parse(lines.join("\n"), id: "chain")
  end

  around do |example|
    Dir.mktmpdir { |directory| @directory = directory and example.run }
  end

  it "writes coordinates, a run configuration and a note, and simulates nothing" do
    handoff = described_class.prepare(structure, engine: :gromacs, directory: @directory)
    expect(handoff.names).to eq(%w[system.pdb md.mdp README.md])
    expect(handoff).not_to be_simulated
    expect(File.read(File.join(@directory, "README.md"))).to match(/Nothing has been simulated/)
  end

  it "writes the step count the length asks for" do
    described_class.prepare(structure, engine: :gromacs, directory: @directory, length: 50)
    expect(File.read(File.join(@directory, "md.mdp"))).to match(/nsteps\s+= 25000000/)
  end

  it "writes an OpenMM script that builds its own topology" do
    handoff = described_class.prepare(structure, engine: :openmm, directory: @directory)
    expect(handoff.names).to include("run.py")
    expect(File.read(File.join(@directory, "run.py"))).to match(/LangevinMiddleIntegrator/)
  end

  it "says the system still needs solvation and equilibration" do
    expect(described_class.prepare(structure, engine: :gromacs, directory: @directory).warnings.first)
      .to match(/not solvated/)
  end

  it "counts the gaps a missing loop leaves in the numbering" do
    broken = RbBioLab::Model::Structure.parse(
      ["ATOM      1  CA  ALA A   1      10.000  10.000  10.000  1.00 80.00           C",
       "ATOM      2  CA  ALA A   9      14.000  10.000  10.000  1.00 80.00           C"].join("\n")
    )
    expect(described_class.prepare(broken, engine: :gromacs, directory: @directory).warnings.join)
      .to match(/1 gap\(s\) in the residue numbering/)
  end

  it "refuses an engine it does not write input for" do
    expect { described_class.prepare(structure, engine: :namd, directory: @directory) }
      .to raise_error(RbBioLab::UnknownComponentError, /no molecular-dynamics input writer/)
  end
end

RSpec.describe RbBioLab::Model::Kinetics do
  it "clears the vector from blood at the half-life the studies measured" do
    run = described_class.simulate(:macaque, vector: :AAV8, timepoints: [0.25])
    expect(run.points.first.vector_fraction).to be_within(0.01).of(0.5)
  end

  it "raises expression to a plateau and holds it while the vector persists" do
    run = described_class.simulate(:macaque, vector: :AAV8, timepoints: [1, 7, 28])
    fractions = run.points.map(&:expression_fraction)
    expect(fractions).to eq(fractions.sort)
    expect(fractions.last).to be > 0.9
  end

  it "lets a transient payload fade instead of holding a plateau" do
    run = described_class.simulate(:mouse, vector: :lnp_mrna, timepoints: [1, 14])
    expect(run.points.last.expression_fraction).to be < 0.01
    expect(run.warnings.join).to match(/the product is transient/)
  end

  it "takes the dose from the published range for that species" do
    run = described_class.simulate(:macaque, vector: :AAV8, weight_kg: 4.0)
    range = RbBioLab::Delivery::Animal::SPECIES[:macaque].vg_per_kg
    expect(run.dose_vg_per_kg).to be_between(range.first, range.last)
    expect(run.total_vg).to eq((run.dose_vg_per_kg * 4.0).round)
  end

  it "says a dose outside the published range leaves the measured shape behind" do
    expect(described_class.simulate(:mouse, vector: :AAV8, dose_vg_per_kg: 1.0e15).warnings.join)
      .to match(/outside the published range/)
  end

  it "always says this is a sketch and not a pharmacokinetic model" do
    expect(described_class.simulate(:rat, vector: :AAV9).warnings.first)
      .to match(/not a pharmacokinetic model/)
  end

  it "refuses a person and a vector it has no profile for" do
    expect { described_class.simulate(:human, vector: :AAV8) }
      .to raise_error(RbBioLab::SafetyRefusal, /does not calculate a dose for a person/)
    expect { described_class.simulate(:mouse, vector: :adenovirus) }
      .to raise_error(RbBioLab::UnknownComponentError, /no kinetic profile/)
  end
end

RSpec.describe RbBioLab::Render::MolecularView do
  let(:structure) do
    lines = (0...40).map do |index|
      format("ATOM  %5d  CA  ALA %1s%4d    %8.3f%8.3f%8.3f  1.00 %5.2f           C",
             index + 1, index < 20 ? "A" : "B", index + 1,
             10 * Math.cos(index * 0.6), index * 0.5, 10 * Math.sin(index * 0.6),
             45.0 + index)
    end
    RbBioLab::Model::Structure.parse(lines.join("\n"), id: "helix")
  end

  it "draws one sphere per residue from its alpha carbon" do
    expect(described_class.spheres(structure).length).to eq(structure.residues.length)
  end

  it "draws one sphere per atom when asked for every atom" do
    expect(described_class.spheres(structure, atoms: true).length).to eq(structure.atoms.length)
  end

  it "gives each chain its own colour" do
    colours = described_class.spheres(structure).map(&:last).uniq
    expect(colours.length).to eq(2)
  end

  it "colours a predicted model by confidence band" do
    colours = described_class.spheres(structure, mode: :confidence).map(&:last).uniq
    expect(colours.length).to be > 1
    expect(colours).to include(described_class::CONFIDENCE_BANDS.last.last)
  end

  it "renders a PNG the size the scene asked for" do
    png = described_class.png(structure, width: 200, height: 160)
    expect(png[0, 8].bytes).to eq([137, 80, 78, 71, 13, 10, 26, 10])
    expect(png[16, 8].unpack("N2")).to eq([200, 160])
  end

  it "turns the structure when a rotation is given" do
    scene = described_class.scene(structure, rotation: 1.0)
    expect(scene.groups.first[:rotation]).to eq(1.0)
    expect(scene.atom_count).to eq(structure.residues.length)
  end

  it "says what the colours mean" do
    expect(described_class.legend(structure, mode: :chains).first).to match(/chain A: protein/)
  end

  it "refuses a mode it does not have" do
    expect { described_class.spheres(structure, mode: :hydrophobicity) }
      .to raise_error(RbBioLab::UnknownComponentError, /unknown view mode/)
  end
end
