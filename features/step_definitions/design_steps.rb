# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

Given("the example target sequence {string}") do |file|
  self.sequence = RbBioLab::IO::Fasta.read(File.join(EXAMPLES, file)).first
end

Given("the target sequence {string}") do |bases|
  self.sequence = RbBioLab::Sequence.new(bases, id: "inline")
end

When("I design guides with {word}") do |nuclease|
  self.guides = RbBioLab.design_guides(sequence, nuclease: nuclease)
end

When("I design the {int} best guides with {word}") do |count, nuclease|
  self.guides = RbBioLab.design_guides(sequence, nuclease: nuclease, top: count)
end

When("I design the {int} best guides with {word} scanning the target for off-targets") do |count, nuclease|
  self.guides = RbBioLab.design_guides(sequence, nuclease: nuclease, top: count,
                                                 reference: sequence.to_s, max_mismatches: 3)
end

When("I try to design guides with {word}") do |nuclease|
  RbBioLab.design_guides(sequence, nuclease: nuclease)
rescue RbBioLab::Error => e
  self.refusal = e
end

Then("I get candidates on both strands") do
  expect(guides.map { |e| e[:guide].strand }.uniq).to contain_exactly(:plus, :minus)
end

Then("I get {int} candidates") do |count|
  expect(guides.length).to eq(count)
end

Then("every candidate sits next to a valid PAM") do
  expect(guides).to all(satisfy { |e| e[:guide].nuclease.pam_matches?(e[:guide].pam) })
end

Then("every candidate is {int} bases long") do |length|
  expect(guides.map { |e| e[:guide].length }.uniq).to eq([length])
end

Then("they are ordered from best to worst") do
  scores = guides.map { |e| e[:rank_score] }
  expect(scores).to eq(scores.sort.reverse)
end

Then("each candidate reports a specificity between 0 and 1") do
  expect(guides).to all(satisfy { |e| (0.0..1.0).cover?(e[:specificity]) })
end

Then("no reported off-target is the candidate's own site") do
  expect(guides.flat_map { |e| e[:off_targets] }).to all(satisfy { |hit| !hit.on_target? })
end

Then("I am told the sequence is too short") do
  expect(refusal).to be_a(RbBioLab::SequenceError)
  expect(refusal.message).to match(/shorter than/)
end
