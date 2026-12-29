# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require "json"
require "tmpdir"
require "rbbiolab"
require "rbbiolab/gui/proteome_windows"
require "rbbiolab/gui/document"

# The proteome reference layer, v2.5.0. Every step goes through the window.
def proteome_window(id, values)
  RbBioLab::Gui::ProteomeWindows.run(id, RbBioLab::Gui::Document.new, values)
end

def proteome_scratch
  @proteome_scratch ||= Dir.mktmpdir("proteome-features")
end

def proteome_file(name, content)
  path = File.join(proteome_scratch, name)
  File.write(path, content)
  path
end

def proteome_notes = Array(@proteome_result&.notes).join(" ")

Given("a UniProt entry I downloaded") do
  @proteome_entry = proteome_file("P68871.json", JSON.dump(
                                                   "primaryAccession" => "P68871",
                                                   "genes" => [{ "geneName" => { "value" => "HBB" } }],
                                                   "organism" => { "scientificName" => "Homo sapiens" },
                                                   "sequence" => { "length" => 147 },
                                                   "features" => [
                                                     { "type" => "Domain", "description" => "Globin",
                                                       "location" => { "start" => { "value" => 3 },
                                                                       "end" => { "value" => 147 } } },
                                                     { "type" => "Modified residue",
                                                       "description" => "N-acetylvaline",
                                                       "location" => { "start" => { "value" => 1 },
                                                                       "end" => { "value" => 1 } } },
                                                     { "type" => "Natural variant",
                                                       "description" => "in sickle cell anaemia",
                                                       "location" => { "start" => { "value" => 7 },
                                                                       "end" => { "value" => 7 } } }
                                                   ],
                                                   "comments" => [
                                                     { "commentType" => "ALTERNATIVE PRODUCTS",
                                                       "isoforms" => [
                                                         { "isoformIds" => ["P68871-1"],
                                                           "name" => { "value" => "1" },
                                                           "isoformSequenceStatus" => "Displayed" }
                                                       ] }
                                                   ]
                                                 ))
end

Given("a PaxDb abundance file measured in {string}") do |tissue|
  @proteome_abundance = proteome_file("pax.txt", "#abundance\n1\t9606.ENSP00000333994\t1200.5\n" \
                                                 "2\t9606.ENSP00000000233\t12.25\n")
  @proteome_tissue = tissue
end

Given("a STRING links file with one text-mining edge and one experimental edge") do
  @proteome_links = proteome_file("links.txt",
                                  "protein1 protein2 neighborhood fusion cooccurence " \
                                  "coexpression experimental database textmining combined_score\n" \
                                  "A B 0 0 0 0 0 0 600 600\n" \
                                  "A C 0 0 0 0 800 900 100 950\n")
end

When("I ask which sources provide modification sites") do
  @proteome_result = proteome_window(:proteome, { kind: "modifications" })
end

When("I look at what the protein is made of") do
  @proteome_result = proteome_window(:protein, { entry: @proteome_entry })
end

When("I read the abundances") do
  @proteome_result = proteome_window(:abundance, { abundance: @proteome_abundance,
                                                   tissue: @proteome_tissue })
end

When("I ask about a protein the file does not hold") do
  @proteome_result = proteome_window(:abundance, { abundance: @proteome_abundance,
                                                   tissue: @proteome_tissue,
                                                   protein: "ENSP00000999999" })
end

When("I list the partners") do
  @proteome_result = proteome_window(:partners, { associations: @proteome_links })
end

Then("each source is listed with its licence") do
  expect(@proteome_result.columns).to include("LICENCE")
  expect(@proteome_result.rows.map { |row| row[2] }).to all(satisfy { |cell| !cell.to_s.empty? })
end

Then("the restricted ones are named as restricted") do
  expect(@proteome_result.rows.map(&:last)).to include("RESTRICTED")
end

Then("the answer says no dataset ships with the application") do
  expect(proteome_notes).to include("No dataset ships with this application")
end

Then("the domains, modifications and variants are listed") do
  kinds = @proteome_result.rows.map(&:first)
  expect(kinds).to include("Domain", "Modified residue", "Natural variant")
end

Then("the answer warns that an edit lands in one isoform and not another") do
  expect(proteome_notes).to include("lands in one isoform and not another")
end

Then("every reading names the tissue") do
  expect(@proteome_result.rows.map { |row| row[2] }.uniq).to eq([@proteome_tissue])
end

Then("the answer gives no copies per cell") do
  expect(proteome_notes).to include("no copy number is given")
end

Then("the answer says it was not measured rather than that it is absent") do
  expect(@proteome_result.title).to include("was not measured")
  expect(proteome_notes).to include("not a measurement of absence")
end

Then("the text-mining edge is marked as inferred") do
  row = @proteome_result.rows.find { |cells| cells[1] == "B" }
  expect(row.last).to eq("inferred")
end

Then("the answer says a score is not a measurement of binding") do
  expect(proteome_notes).to include("not a measurement of binding")
end
