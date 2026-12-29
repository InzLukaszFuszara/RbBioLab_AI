# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require "rbbiolab/gui/design_windows"
require "rbbiolab/gui/document"

Given("the window has the example target sequence open") do
  @document = RbBioLab::Gui::Document.new
  @document.open(:fasta, File.expand_path("../../examples/HBB_exon1.fa", __dir__))
end

When("I ask for the target context of {string}") do |cell_type|
  @result = RbBioLab::Gui::DesignWindows.run(:target_context, @document, cell_type: cell_type)
end

Then("it says whether homology-directed repair is available there") do
  expect(@result.lines.join(" ")).to match(/HDR: (available|not available)/)
end

Then("the answer is a refusal, and it says the cell type is germline") do
  expect(@result).to be_refusal
  expect(@result.lines.join(" ")).to include("germline")
end

When("I classify a missense variant in {string} with no functional evidence") do |gene|
  @result = RbBioLab::Gui::DesignWindows.run(:mechanism, @document,
                                             gene: gene, consequence: "missense")
end

Then("the verdict is {string} and the sentences behind it are shown") do |verdict|
  expect(@result.title).to include(verdict)
  expect(@result.lines).not_to be_empty
end

When("I design the guides, keeping the best {int}") do |top|
  @result = RbBioLab::Gui::DesignWindows.run(:find_guides, @document, top: top)
end

Then("{int} candidates are shown with their on-target and specificity scores") do |count|
  expect(@result.rows.length).to eq(count)
  expect(@result.columns).to include("ON-TGT", "SPEC")
end

Then("the answer names the scoring model that ranked them") do
  expect(@result.notes.last).to include(RbBioLab::Design::Scoring::MODEL_VERSION)
end

Then("the window holds those candidates for the next command") do
  expect(@document.guides.length).to eq(@result.rows.length)
end

When("I scan the open sequence for the best candidate") do
  spacer = RbBioLab::Gui::DesignWindows.run(:find_guides, @document, top: 1).rows.first.first.to_s
  @result = RbBioLab::Gui::DesignWindows.run(:scan_offtargets, @document,
                                             spacer: spacer, max_mismatches: 3)
end

Then("every hit is reported with its bulge as well as its mismatches") do
  expect(@result.columns).to include("MM", "BULGE")
  expect(@result.rows).not_to be_empty
end

When("I ask for a base editor that writes a base no editor writes") do
  RbBioLab::Gui::DesignWindows.run(:base_editor, @document, position: 60, to: "G")
rescue RbBioLab::Error => e
  @refusal = e
end

Then("it says to try prime editing instead") do
  expect(@refusal.message).to include("try prime editing")
end

When("no genome is open") do
  @document.set(:genome, nil)
end

Then("the off-target scan runs in the window") do
  expect(RbBioLab::Gui::DesignWindows.long?(:scan_offtargets, @document)).to be(false)
end

When("a genome is open") do
  @document.set(:genome, "genome.fa")
end

Then("the off-target scan runs off the main loop, where it can be cancelled") do
  expect(RbBioLab::Gui::DesignWindows.long?(:scan_offtargets, @document)).to be(true)
end
