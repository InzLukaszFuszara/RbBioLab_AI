# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require "json"
require "tmpdir"
require "rbbiolab/gui/notebook_windows"
require "rbbiolab/gui/document"

def notebook_document
  @notebook_document ||= RbBioLab::Gui::Document.new
end

def notebook_window(id, values)
  RbBioLab::Gui::NotebookWindows.run(id, notebook_document, values)
end

def notebook_directory
  @notebook_directory ||= Dir.mktmpdir
end

def notebook_project
  RbBioLab::Project.new(name: "HBB correction", gene: "HBB",
                        design: { gene: "HBB", context: :hspc })
end

When("I open a protocol of two steps in the window") do
  path = File.join(notebook_directory, "protocol.json")
  File.write(path, JSON.generate(name: "Nucleofection",
                                 steps: [{ text: "Thaw the cells", critical: true },
                                         { text: "Mix the RNP" }]))
  @result = notebook_window(:protocol, protocol: path)
end

Then("the steps are listed") do
  expect(@result.rows.length).to eq(2)
end

Then("it says an experiment records the version's digest") do
  expect(@result.notes.join(" ")).to include("digest")
end

When("I add {int} ul of {string} to the freezer") do |amount, item|
  @inventory_file = File.join(notebook_directory, "inventory.json")
  @result = notebook_window(:inventory, inventory: @inventory_file, item: item,
                                        amount: amount.to_f, unit: "ul", location: "freezer",
                                        lot: "L1", expires_on: "2027-06-01")
end

When("I take {int} ul of it for an experiment") do |amount|
  @result = notebook_window(:inventory, inventory: @inventory_file, item: "Cas9",
                                        amount: amount.to_f, consume: true)
end

Then("{int} ul is left, counted from the movements") do |left|
  expect(@result.rows.first.join(" ")).to include(left.to_s)
  expect(@result.notes.join(" ")).to include("sum of the movements")
end

When("I split a sample {int} to {int} twice") do |_one, ratio|
  @result = notebook_window(:passages, name: "HSPC", passages: [ratio.to_f, ratio.to_f])
end

Then("the doublings since the thaw are shown, from the split ratios") do
  expect(@result.lines.join(" ")).to match(/population doubling\(s\) since the thaw/)
  expect(@result.lines.join(" ")).to include("from the split ratios")
end

When("I write an amplicon pipeline") do
  @result = notebook_window(:pipeline, kind: "amplicon", output: notebook_directory)
end

Then("the files are written") do
  expect(Dir.children(notebook_directory)).not_to be_empty
end

Then("the answer says nothing was executed") do
  expect(@result.notes.join(" ")).to include("Nothing has been executed")
end

When("I seal the open project's audit trail") do
  notebook_document.project = notebook_project
  @audit_file = File.join(notebook_directory, "audit.json")
  @result = notebook_window(:trail, seal: true, audit: @audit_file)
end

Then("the digest is shown") do
  expect(@result.lines.join(" ")).to include("Digest:")
end

Then("it says the seal does not say who wrote the file") do
  expect(@result.notes.join(" ")).to include("does not say who wrote the file")
end

When("I seal the trail and then change an entry") do
  notebook_document.project = notebook_project
  @audit_file = File.join(notebook_directory, "audit.json")
  notebook_window(:trail, seal: true, audit: @audit_file)
  sealed = JSON.parse(File.read(@audit_file))
  sealed["entries"].first["what"] = "something else"
  File.write(@audit_file, JSON.generate(sealed))
end

Then("verifying it reports the chain as broken") do
  expect(notebook_window(:trail, audit: @audit_file).title).to include("broken")
end

After do
  FileUtils.remove_entry(@notebook_directory) if @notebook_directory &&
                                                 File.exist?(@notebook_directory)
  @notebook_directory = nil
  @notebook_document = nil
end
