# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require "tmpdir"
require "rbbiolab"
require "rbbiolab/gui/product_windows"
require "rbbiolab/gui/document"

# Product characterisation, v2.11.0. Every step goes through the window.
def product_window(id, values)
  RbBioLab::Gui::ProductWindows.run(id, RbBioLab::Gui::Document.new, values)
end

def product_scratch
  @product_scratch ||= Dir.mktmpdir("product")
end

def product_text
  result = @product_result
  ([result.title] + result.rows.flatten + Array(result.notes)).join(" ")
end

Given("the editor's protein sequence as a file of my own") do
  path = File.join(product_scratch, "editor.fa")
  File.write(path, ">editor\nMKRTANGSEFDPCIIIMWNGQQ\n")
  @product_protein = path
end

When("I ask for the quality attributes of an AAV preparation") do
  @product_result = product_window(:attributes, { product: "aav" })
end

When("I report an endotoxin measurement") do
  @product_result = product_window(:impurities, { impurities: { "endotoxin" => "0.05" } })
end

When("I scan it for stability liabilities") do
  @product_result = product_window(:stability, { residues: @product_protein })
end

When("I plan the complement panel for a systemic infusion") do
  @product_result = product_window(:biomarkers,
                                   { panels: %w[complement], delivery: "systemic" })
end

When("I plan the research panel") do
  @product_result = product_window(:biomarkers, { panels: %w[research] })
end

When("I ask whether a methylation effect holds after 90 days in dividing cells") do
  @product_result = product_window(:durability,
                                   { mark: "5mC", interval: 90, dividing: true })
end

Then("each attribute says what its measurement does not establish") do
  column = @product_result.columns.index("DOES_NOT_TELL_YOU")
  expect(@product_result.rows.map { |row| row[column] }).to all(match(/\S/))
end

Then("the answer says no limit is set here") do
  expect(product_text).to include("No limit is set here")
end

Then("the answer says this is not a release decision") do
  expect(product_text).to include("not a release decision")
end

Then("the unmeasured attributes are shown as not measured") do
  expect(@product_result.rows.map { |row| row[1] }).to include("not measured")
end

Then("the answer says an unmeasured attribute is missing and not passing") do
  expect(product_text).to include("missing, not passing")
end

Then("the assay's blind spot is on screen beside the result") do
  column = @product_result.columns.index("WHAT_THE_ASSAY_CANNOT_SEE")
  expect(@product_result.rows.first[column]).to match(/\S/)
end

Then("the impurities nobody measured are listed") do
  expect(@product_result.rows.map { |row| row[1] }).to include("not measured")
end

Then("the answer says a motif is not a rate") do
  expect(product_text).to include("not a rate")
end

Then("the answer calculates no shelf life") do
  expect(product_text).to include("No shelf life")
end

Then("the answer says the sites found are not defects") do
  expect(product_text).to include("not a defect")
end

Then("the answer says complement activates in the tube") do
  expect(product_text).to include("activates in the tube")
end

Then("the answer asks for the baseline before the infusion") do
  expect(product_text).to include("baseline before the infusion")
end

Then("the answer says a clock is not a biological age") do
  expect(product_text).to include("not a biological age")
end

Then("every marker carries its evidence level") do
  column = @product_result.columns.index("EVIDENCE")
  expect(@product_result.rows.map { |row| row[column] }).to all(match(/\S/))
end

Then("the interval is in the answer as the claim itself") do
  expect(@product_result.title).to include("90 day(s), which is the claim")
end

Then("the word permanent is used only to deny it") do
  claiming = product_text.split(/(?<=\.)\s+/).grep(/permanent/i)
  expect(claiming).to all(match(/Nothing here is/))
end

Then("the answer says redosing is limited by immunity") do
  expect(product_text).to include("Redosing is limited by immunity")
end
