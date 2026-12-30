# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

When("I assign secondary structure to the example capsid structure") do
  @structure = RbBioLab::Model::Structure.read("examples/1A8O.pdb")
  @assignment = RbBioLab::Model::SecondaryStructure.assign(@structure)
end

Then("the helices match the ones the depositor recorded in the file") do
  agreement = RbBioLab::Model::SecondaryStructure.agreement(@structure, @assignment)
  expect(agreement.fraction).to be >= 0.9
end

Then("it says the assignment is this project's code and not DSSP's") do
  expect(@assignment.basis).to include("not DSSP's code")
end

Then("it lists what it does not assign") do
  expect(@assignment.limits).not_to be_empty
end

When("I compare my assignment with the file's own records") do
  structure = RbBioLab::Model::Structure.read("examples/1A8O.pdb")
  @agreement = RbBioLab::Model::SecondaryStructure.agreement(structure)
end

Then("it says a difference is not an error on either side") do
  expect(@agreement.note).to include("not an error on either side")
end

When("I ask for secondary structure of a structure with no protein backbone") do
  nucleic = RbBioLab::Model::Structure.parse(
    "ATOM      1  P    DA A   1      10.000  10.000  10.000  1.00 20.00           P\n",
    id: "TEST"
  )
  @error = begin
    RbBioLab::Model::SecondaryStructure.assign(nucleic)
    nil
  rescue RbBioLab::Error => e
    e
  end
end

Then("it refuses rather than guessing a fold") do
  expect(@error.message).to include("no protein backbone")
end

When("I fold the sequence {string}") do |sequence|
  @fold = RbBioLab::Model::Folding.mfe(sequence)
end

When("I fold {string} with a parameter table of my own") do |sequence|
  table = %w[A C G U].product(%w[A C G U]).to_h { |pair| [pair.join, -5.0] }
  @fold = RbBioLab::Model::Folding.mfe(sequence, stacks: table)
end

Then("the structure is {string}") do |structure|
  expect(@fold.structure).to eq(structure)
end

Then("the energy is below zero") do
  expect(@fold.energy).to be_negative
end

Then("it says the absolute free energy is not a measurement") do
  expect(@fold.limits.join(" ")).to include("not a measurement")
end

Then("it says the loop penalties are this project's own") do
  expect(@fold.parameters[:internal][:own]).to be true
  expect(@fold.limits.join(" ")).to include("RbBioLab AI's own")
end

Then("no pair is made and the energy is zero") do
  expect(@fold).to be_unfolded
  expect(@fold.energy).to eq(0.0)
end

Then("it says the energies come from the table I supplied") do
  expect(@fold.notes.join(" ")).to include("the parameter table you supplied")
end

SCAFFOLD = "GUUUUAGAGCUAGAAAUAGCAAGUUAAAAUAAGGCUAGUCCGUUAUCAACUUGAAAAAGUGGCACCGAGUCGGUGC"

When("I ask for the ensemble of {string}") do |sequence|
  @pairing = RbBioLab::Model::Ensemble.pairing(sequence)
  @fold = RbBioLab::Model::Folding.mfe(sequence)
end

When("I ask for the ensemble of the guide scaffold") do
  @pairing = RbBioLab::Model::Ensemble.pairing(SCAFFOLD)
end

When("I ask what it costs to open bases {int} to {int} of {string}") do |from, to, sequence|
  @opening = RbBioLab::Model::Ensemble.opening(sequence, from: from - 1, length: to - from + 1)
end

Then("the centroid is the structure the best fold also finds") do
  expect(@pairing.centroid).to eq(@fold.pairs.sort)
end

Then("the ensemble free energy is at or below the best fold's") do
  expect(@pairing.ensemble_energy).to be <= @pairing.mfe_energy
end

Then("it says how much of the ensemble takes the best structure") do
  expect(@pairing.notes.join(" ")).to match(/structure is taken in \d+\.\d% of the ensemble/)
end

Then("it says the ensemble spreads over many structures") do
  expect(@pairing).to be_diverse
  expect(@pairing.notes.join(" ")).to include("spreads over many structures")
end

Then("every base is paired in at most all of the ensemble") do
  totals = Hash.new(0.0)
  @pairing.probabilities.each do |(left, right), probability|
    totals[left] += probability
    totals[right] += probability
  end
  expect(totals.values.max).to be <= 1.0 + 1e-6
end

Then("the cost is above zero") do
  expect(@opening.energy).to be > 0.0
end

Then("the cost is zero") do
  expect(@opening.energy).to eq(0.0)
end

Then("it says a strand binding there pays for opening it first") do
  expect(@opening.notes.join(" ")).to include("pays for opening it first")
end

Then("it says an opening energy is not a binding affinity") do
  expect(@opening.limits.join(" ")).to include("not a binding affinity")
end

Then("it says the window is open by construction rather than by preference") do
  expect(@opening.notes.join(" ")).to include("open by construction rather than by preference")
end

When("I read the example alignment's modification tags") do
  @report = RbBioLab::Validation::ModifiedBases.read(File.join(EXAMPLES, "HBB_methylation.sam"))
end

When("I read a reverse-strand alignment whose first cytosine is modified") do
  line = "r2\t16\tchr11\t101\t60\t9M\t*\t0\t0\tAGCTCGCTA\tIIIIIIIII\tMM:Z:C+m,0;\tML:B:C,250"
  @call = RbBioLab::Validation::ModifiedBases.calls_for(RbBioLab::IO::Sam.record(line)).first
end

When("I read an alignment of a hard-clipped read") do
  line = "r5\t0\tchr11\t101\t60\t2H7M\t*\t0\t0\tGCTCGCTA\tIIIIIIII\tMM:Z:C+m,0;\tML:B:C,250"
  @clipped = RbBioLab::IO::Sam.record(line)
end

Then("each call carries the position it aligned to and what the caller thought") do
  expect(@report.calls).not_to be_empty
  expect(@report.calls.map(&:position)).to all(be_positive)
  expect(@report.calls.map(&:probability)).to all(be_between(0.0, 1.0))
end

Then("a base between the thresholds is reported as no call") do
  expect(@report.counted(:no_call)).to be_positive
  expect(@report.notes.join(" ")).to include("no call, not unmodified")
end

Then("it says the call is the basecaller's rather than this application's") do
  expect(@report.limits.join(" ")).to include("basecaller's, read back without being")
end

Then("the call lands on the reference position that base aligns to") do
  expect(@call.position).to eq(106)
end

Then("the call says it was made on the minus strand") do
  expect(@call.strand).to eq(:minus)
end

Then("it refuses rather than counting through the bases that are gone") do
  expect { RbBioLab::Validation::ModifiedBases.calls_for(@clipped) }
    .to raise_error(RbBioLab::Error, /hard-clipped/)
end

Then("the reads can be handed to the methylation map as patterns") do
  pattern = RbBioLab::Validation::ModifiedBases.pattern(@report)
  view = RbBioLab::Browser::MethylationMap.view(reads: pattern[:reads],
                                                positions: pattern[:positions])
  expect(view.rows).not_to be_empty
end
