# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require "tmpdir"
require "rbbiolab/gui/construct_windows"
require "rbbiolab/gui/document"

Given("the studio has the example sequence open") do
  @document = RbBioLab::Gui::Document.new
  @document.open(:fasta, File.expand_path("../../examples/HBB_exon1.fa", __dir__))
end

When("I design a donor that writes {string} at position {int}") do |base, position|
  @result = RbBioLab::Gui::ConstructWindows.run(:donor, @document, position: position, to: base)
end

Then("the template is shown with the length of each homology arm") do
  expect(@result.kind).to eq(:sequence)
  expect(@result.notes.join(" ")).to match(%r{arms \d+/\d+})
end

Then("every blocking change says why it is there") do
  @result.notes.grep(/Blocking change/).each { |note| expect(note).to match(/: \S/) }
end

When("I map the open construct") do
  @result = RbBioLab::Gui::ConstructWindows.run(:plasmid, @document, name: "pExample")
end

Then("what is on the map is listed") do
  expect(@result.columns).to include("KIND", "START", "STOP")
end

Then("it says the ring is drawn as a line until the instanced pipeline lands") do
  expect(@result.notes.join(" ")).to include("drawn as a line")
end

When("I digest the construct with {string}") do |enzyme|
  @result = RbBioLab::Gui::ConstructWindows.run(:digest, @document, enzymes: [enzyme])
end

Then("every fragment is reported with the end it is left with") do
  expect(@result.columns).to include("LEFT", "RIGHT")
  @result.rows.each { |row| expect(row.last.to_s).not_to be_empty }
end

When("I build a selection cassette with the {string} marker") do |marker|
  @result = RbBioLab::Gui::ConstructWindows.run(:cassette, @document, marker: marker)
end

Then("the layout and its length are shown") do
  expect(@result.title).to match(/\d+ bp/)
end

Then("each part says where its bases come from and under which licence") do
  expect(@result.lines.join(" ")).to match(/Addgene|licen/i)
end

When("I export the construct from the window as GenBank") do
  @directory = Dir.mktmpdir
  @path = File.join(@directory, "construct.gb")
  @result = RbBioLab::Gui::ConstructWindows.run(:export, @document, output: @path,
                                                                    format: "genbank")
end

Then("the file is written where I asked") do
  expect(File.exist?(@path)).to be(true)
end

Then("the answer says nothing was sent anywhere") do
  expect(@result.lines.join(" ")).to include("Nothing was sent anywhere")
ensure
  FileUtils.remove_entry(@directory) if @directory && File.exist?(@directory)
end

Then("every construct window runs in the window itself") do
  RbBioLab::Gui::ConstructWindows::ASKS.each_key do |id|
    expect(RbBioLab::Gui::ConstructWindows.long?(id, @document)).to be(false)
  end
end
