# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require "tmpdir"
require "rbbiolab"
require "rbbiolab/gui/epigenome_edit_windows"
require "rbbiolab/gui/document"

# Epigenome editing as its own modality, v2.3.0. Every step goes through the
# window rather than the library behind it, so that what the user sees is what
# the scenario checks.
def editing_window(id, values)
  document = RbBioLab::Gui::Document.new
  document.sequence = @editing_sequence
  RbBioLab::Gui::EpigenomeEditWindows.run(id, document, values)
end

def editing_scratch
  @editing_scratch ||= Dir.mktmpdir("epigenome-editing-features")
end

def editing_file(name, content)
  path = File.join(editing_scratch, name)
  File.write(path, content)
  path
end

def editing_design(id, **extra)
  @editing_refusal = nil
  @editing_result = editing_window(id, { gene: "MYOD1", cell_type: @editing_cell_type,
                                         annotation: @editing_annotation,
                                         sequence_start: @editing_offset, top: 5 }.merge(extra))
rescue RbBioLab::Error => e
  @editing_refusal = e
end

def editing_notes = Array(@editing_result&.notes).join(" ")

Given("a promoter sequence with one annotated start site in {string}") do |cell_type|
  srand(31)
  @editing_sequence = RbBioLab::Sequence.new(Array.new(1_500) { %w[A C G T].sample }.join,
                                             id: "promoter")
  @editing_annotation = editing_file("one.bed", "chr11\t17741000\t17741001\tMYOD1\t0\t+\n")
  @editing_offset = 17_741_000 - 700 + 1
  @editing_cell_type = cell_type
end

Given("a promoter sequence with two annotated start sites in {string}") do |cell_type|
  step("a promoter sequence with one annotated start site in \"#{cell_type}\"")
  @editing_annotation = editing_file("two.bed", "chr11\t17741000\t17741001\tMYOD1.1\t0\t+\n" \
                                                "chr11\t17746000\t17746001\tMYOD1.2\t0\t+\n")
end

When("I design a repressor against that start site") do
  editing_design(:repress)
end

When("I design a repressor against that gene") do
  editing_design(:repress)
end

When("I design an activator against that start site") do
  editing_design(:activate)
end

When("I aim an activator at an enhancer") do
  editing_design(:activate, enhancer: "chr11:17740301-17740900")
end

When("I aim p300 at the same enhancer") do
  editing_design(:activate, effector: "p300", enhancer: "chr11:17740301-17740900")
end

When("I list the effector catalogue") do
  @editing_result = editing_window(:effectors, {})
end

Then("every guide offered lands inside the effector's window") do
  expect(@editing_result.rows).not_to be_empty
  expect(@editing_result.rows.map(&:last).uniq).to all(match(/best|inside/))
end

Then("the answer says that tiling several guides is how this is done") do
  expect(editing_notes).to include("Tile several guides")
end

Then("each candidate shows its own sequence score as well as its distance") do
  expect(@editing_result.columns).to include("ON-TGT", "DIST")
  expect(@editing_result.rows.first[3].to_f).to be > 0.0
end

Then("nothing in the answer predicts how far expression will move") do
  expect(editing_notes).not_to match(/\d+(\.\d+)?[- ]?fold/i)
  expect(editing_notes).to include("No fold-change is predicted")
end

Then("the answer says the question for an activator is how much, not whether") do
  expect(editing_notes).to include("how much, not whether")
end

Then("the answer says this is a different risk profile, not the absence of risk") do
  expect(editing_notes).to include("a different risk profile, not the absence of risk")
end

Then("the design is refused and the refusal names both start sites") do
  expect(@editing_refusal).to be_a(RbBioLab::Error)
  expect(@editing_refusal.message).to include("chr11:17741001", "chr11:17746001")
end

Then("the refusal says a single position would be a guess") do
  expect(@editing_refusal.message).to include("A single position here is a guess")
end

Then("the design is refused as germline editing") do
  expect(@editing_result).to be_refusal
  expect(@editing_result.lines.join(" ")).to match(/germline/i)
end

Then("the design is refused and names the activator shown to work from enhancers") do
  expect(@editing_refusal).to be_a(RbBioLab::ValidationError)
  expect(@editing_refusal.message).to include("p300")
end

Then("guides are offered inside the element") do
  expect(@editing_refusal).to be_nil
  expect(@editing_result.rows).not_to be_empty
end

Then("each entry names the system it was shown in and carries an evidence level") do
  RbBioLab::Epigenome::Effectors::REGISTRY.each_value do |effector|
    expect(effector.system).not_to be_empty
    expect(editing_notes).to include(effector.claim.to_s)
  end
end
