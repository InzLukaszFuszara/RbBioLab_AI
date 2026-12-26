# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require "tmpdir"

Given("a structure with a protein chain and a DNA chain") do
  @structure = RbBioLab::Model::Structure.parse(mixed_structure_text, id: "mini")
end

Given("a predicted model with per-residue confidence") do
  @structure = RbBioLab::Model::Structure.parse(predicted_structure_text)
end

Given("a structure of a protein, a guide and two DNA strands") do
  @structure = RbBioLab::Model::Structure.parse(complex_structure_text, id: "complex")
end

When("I read the structure") do
  @model = @structure
end

Then("the chains are sorted into protein and nucleic acid") do
  expect(@model.nucleic_chains).not_to be_empty
  expect(@model.chains - @model.nucleic_chains).not_to be_empty
end

Then("the secondary structure comes from the file rather than being computed") do
  expect(@model.helices.length).to eq(1)
end

Then("each residue reports the confidence the prediction gave it") do
  expect(@model.residue("A", 1).confidence).to be > 90
  expect(@model.mean_confidence).not_to be_nil
end

When("I assemble the complex") do
  @assembly = RbBioLab::Model::Complex.assemble(@structure)
end

When("I assemble the complex with a different spacer") do
  @assembly = RbBioLab::Model::Complex.assemble(@structure, spacer: "GTAACGGCAGACTTCTCCTC")
end

Then("the guide chain and both DNA strands are identified") do
  expect(@assembly.guide_chain).not_to be_nil
  expect([@assembly.target_chain, @assembly.non_target_chain]).to all(be_truthy)
end

Then("the residues that read the PAM are named") do
  expect(@assembly.pam_contacts.values.map { |entry| entry[:label] }).to include("R1333")
end

Then("the interface between the protein and the nucleic acid is measured") do
  expect(@assembly.interface_size).to be_positive
end

Then("RbBioLab AI says the coordinates are unchanged and the letters are not") do
  expect(@assembly.notes.join).to match(/same geometry with different letters/)
end

When("I compute the duplex energy of a spacer") do
  @energy = RbBioLab::Model::Energetics.hybridisation("GTAACGGCAGACTTCTCCTC")
end

Then("the heteroduplex table is used and not the DNA one") do
  expect(@energy).to be_within(0.01).of(-24.58)
end

When("I fold a guide that pairs with itself") do
  @folding = RbBioLab::Model::Energetics.fold("GGGGCCCCAAAGGGGCCCC")
end

Then("the hairpin is reported with its stability") do
  expect(@folding).to be_folded
  expect(@folding.energy).to be_negative
end

Then("RbBioLab AI says it is one hairpin and not an ensemble energy") do
  expect(@folding.notes.last).to match(/does not compute a partition function/)
end

When("I prepare a molecular-dynamics run") do
  @directory = Dir.mktmpdir
  @handoff = RbBioLab::Model::Dynamics.prepare(@structure, engine: :gromacs, directory: @directory)
end

Then("the input files are written") do
  expect(@handoff.names).to include("system.pdb")
  @handoff.names.each { |name| expect(File).to exist(File.join(@directory, name)) }
end

Then("RbBioLab AI states plainly that nothing was simulated") do
  expect(@handoff).not_to be_simulated
  expect(File.read(File.join(@directory, "README.md"))).to match(/Nothing has been simulated/)
end

Then("the remaining preparation steps are listed") do
  expect(@handoff.warnings.first).to match(/not solvated/)
end

When("I sketch the kinetics of an AAV8 vector in a macaque") do
  @run = RbBioLab::Model::Kinetics.simulate(:macaque, vector: :AAV8, timepoints: [0.25, 7, 28])
end

Then("the vector clears at the half-life the studies measured") do
  expect(@run.points.first.vector_fraction).to be_within(0.01).of(0.5)
end

Then("expression rises to a plateau") do
  expect(@run.points.last.expression_fraction).to be > 0.9
end

Then("the sketch says it is not a pharmacokinetic model") do
  expect(@run.warnings.first).to match(/not a pharmacokinetic model/)
end

When("I ask for the kinetics in a person") do
  @refusal = begin
    RbBioLab::Model::Kinetics.simulate(:human, vector: :AAV8)
  rescue RbBioLab::SafetyRefusal => e
    e
  end
end

Then("RbBioLab AI refuses") do
  expect(@refusal).to be_a(RbBioLab::SafetyRefusal)
end

When("I draw the structure") do
  @png = RbBioLab::Render::MolecularView.png(@structure, width: 200, height: 160)
  @legend = RbBioLab::Render::MolecularView.legend(@structure, mode: :chains)
end

Then("a PNG of the requested size comes back") do
  expect(@png[0, 8].bytes).to eq([137, 80, 78, 71, 13, 10, 26, 10])
  expect(@png[16, 8].unpack("N2")).to eq([200, 160])
end

Then("the legend says what each colour means") do
  expect(@legend.length).to eq(@structure.chains.length)
end
