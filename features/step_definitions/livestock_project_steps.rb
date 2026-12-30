# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require "rbbiolab/gui/livestock_windows"
require "rbbiolab/gui/design_windows"
require "rbbiolab/gui/crop_windows"
require "rbbiolab/gui/construct_windows"
require "rbbiolab/gui/document"

LIVESTOCK = File.expand_path("../../examples/livestock", __dir__)

# The window layer these scenarios drive. That the ribbon's buttons are wired
# to it at all is settled by the five livestock visual scenarios, which press
# the real widgets and photograph what happened.
def stock_run(id, document, values = {})
  RbBioLab::Gui::LivestockWindows.run(id, document, values)
end

# Opens one of the fetched farm loci in the document.
def stock_open(document, file)
  document.open(:fasta, File.join(LIVESTOCK, file))
  document
end

# Where a codon begins in an open reading frame found by its start codon.
def stock_codon(sequence, number, start_codon: "ATGGTGAAAAG")
  sequence.to_s.index(start_codon) + ((number - 1) * 3)
end

Given("the farm reference genomes are loaded") do
  @breeds = RbBioLab::Livestock::Breeds.all
  expect(@breeds).not_to be_empty
  @document = RbBioLab::Gui::Document.new
end

Given("the window has the pig CD163 locus open") do
  stock_open(@document, "pig_CD163_exon7.fa")
end

Given("the window has the chicken SLC9A1 locus open") do
  stock_open(@document, "chicken_SLC9A1_W38.fa")
end

Given("the window has the derived bovine BLAD allele open") do
  stock_open(@document, "cattle_ITGB2_BLAD_allele.fa")
end

Given("the window has the derived bovine CVM allele open") do
  stock_open(@document, "cattle_SLC35A3_CVM_allele.fa")
end

Given("the window has the ovine PRNP transcript open") do
  stock_open(@document, "sheep_PRNP_ARQ_mrna.fa")
end

# -- pig -------------------------------------------------------------------

When("I plan the deletion between the published guides SL26 and SL28") do
  @result = RbBioLab::Gui::CropWindows.run(:excise, @document,
                                           { left_spacer: "GAATCGGCTAAGCCCACTGT",
                                             right_spacer: "CCCATGCCATGAAGAGGGTA" })
end

Then("the deletion removes a whole number of codons") do
  expect(@result.title).to include("whole number of codons")
  expect(@result.title).to include("486 bp")
end

Then("the junction the two ends would make is shown") do
  expect(@result.lines.grep(/junction/i)).not_to be_empty
end

Then("an inversion of the same fragment is named among the outcomes") do
  expect(@result.lines.join(" ")).to include("inversion")
end

Then("no rate is given for any of them") do
  expect(@result.notes.join(" ")).to include("No rate is given")
end

When("I ask what an injected zygote gives in the pig") do
  @result = stock_run(:founder, @document, { founder_route: "zygote_injection", species: "pig" })
end

Then("the answer says the founder is a mosaic") do
  expect(@result.title).to include("mosaic")
end

Then("it asks for more than one tissue to be genotyped") do
  expect(@result.lines.join(" ")).to include("more than one tissue")
end

Then("it asks for transmission to the next generation before anything is a line") do
  expect(@result.lines.join(" ")).to include("genotype the offspring")
  expect(@result.notes.join(" ")).to include("A founder is not a line")
end

Then("it gives no editing efficiency and no timetable") do
  expect(@result.notes.join(" ")).to include("No editing efficiency")
end

# -- chicken ---------------------------------------------------------------

When("I design a donor that removes the codon for tryptophan 38") do
  sequence = @document.sequence
  codon = sequence.to_s.index("GCCGACGCCACGCGTGTCTCCGAGCCCACC") + 30
  @result = RbBioLab::Gui::ConstructWindows.run(:donor, @document,
                                                { spacer: "TCCCCACGGCTGCTCCCAGG",
                                                  position: codon, delete: 3 })
end

Then("the donor reads through the deletion without that codon") do
  text = @result.lines.join(" ")
  expect(text).to include("GAGCCCACCGAGCAGCCGTGG")
  expect(text).not_to include("GAGCCCACCTGGGAGCAGCCG")
end

Then("the donor is offered as a single-stranded oligo") do
  expect([@result.title, *@result.lines, *@result.notes].join(" ")).to include("ssODN")
end

Then("the answer says how long the arms are") do
  expect([@result.title, *@result.lines, *@result.notes].join(" ")).to match(/arms \d+/)
end

When("I ask what edited primordial germ cells give in the chicken") do
  @result = stock_run(:founder, @document,
                      { founder_route: "primordial_germ_cells", species: "chicken" })
end

Then("the answer says the cells are genotyped before any animal exists") do
  expect(@result.lines.join(" ")).to include("before any animal exists")
end

Then("it says the founder is a germ-line chimaera that must be bred") do
  expect(@result.lines.join(" ")).to include("germ-line chimaera")
end

# -- cattle, BLAD ----------------------------------------------------------

When("I ask which base editor could restore aspartate 128") do
  codon = @document.sequence.to_s.index("ACCTTCCGGAGGGCCAAGGGCTACCCCATC") + 30
  @result = RbBioLab::Gui::DesignWindows.run(:base_editor, @document,
                                             { position: codon + 1, from: "G", to: "A" })
end

Then("only cytosine editors are offered, each with a guide on the minus strand") do
  expect(@result.rows).not_to be_empty
  expect(@result.rows.map { |row| row[3].to_s }.uniq).to eq(["minus"])
  expect(@result.rows.map { |row| row[0].to_s }).to all(match(/BE4|YE1|APOBEC/))
end

Then("one bystander is reported in the same window") do
  expect(@result.rows.map { |row| row[5].to_s }.uniq).to eq(["1"])
end

Then("the answer says the bystander has to be checked against the protein") do
  expect(@result.notes.join(" ")).to include("changes the protein")
end

When("I ask for the published carrier surveys of the BLAD allele") do
  @result = stock_run(:carriers, @document, { disease_allele: "blad" })
end

Then("each survey is reported with its breed, its country and its source") do
  expect(@result.columns).to include("BREED", "WHERE", "SOURCE")
  expect(@result.rows.length).to eq(2)
  expect(@result.rows.map { |row| row[5] }.uniq).to eq(["Shuster et al. 1992"])
end

Then("the answer says a carrier frequency and an allele frequency are different numbers") do
  expect(@result.notes.join(" ")).to include("different numbers")
end

Then("no single prevalence is given for the allele") do
  expect(@result.notes.join(" ")).to include("never averaged into a prevalence")
end

When("I give my own counts of {int} reference animals and {int} carriers") do |reference, carriers|
  @result = stock_run(:carriers, @document,
                      { disease_allele: "blad", genotypes: [reference, carriers, 0] })
end

Then("the carrier frequency is reported as {int} per cent of {int} animals") do |percent, animals|
  expect(@result.notes.join(" ")).to include("carrier frequency #{percent}.0%")
  expect(@result.notes.join(" ")).to include("in #{animals} animals")
end

Then("the allele frequency is reported as {float}") do |value|
  expect(@result.notes.join(" ")).to include("allele frequency #{value}")
end

Then("the answer says Hardy-Weinberg assumes random mating, which a breed does not") do
  expect(@result.notes.join(" ")).to include("random mating")
end

# -- sheep -----------------------------------------------------------------

When("I check the guide that nicks beside codon 171 against the codons that segregate") do
  sequence = @document.sequence
  @result = stock_run(:variation, @document,
                      { spacer: "TGGTTACTATACTGATCCAC",
                        segregating: { "codon 136" => stock_codon(sequence, 136).to_s,
                                       "codon 154" => stock_codon(sequence, 154).to_s,
                                       "codon 171" => stock_codon(sequence, 171).to_s } })
end

Then("codon 171 is reported inside the seed of that guide") do
  expect(@result.title).to include("seed")
  row = @result.rows.find { |entry| entry[0] == "codon 171" }
  expect(row[2]).to eq("in_seed")
end

Then("codons 136 and 154 are reported outside the protospacer") do
  outside = @result.rows.select { |row| row[2] == "outside" }.map { |row| row[0] }
  expect(outside).to contain_exactly("codon 136", "codon 154")
end

Then("the answer says the reference is one animal") do
  expect(@result.notes.join(" ")).to include("reference assembly is one animal")
end

When("I ask the window for the farm reference genomes") do
  @result = stock_run(:herds, @document, {})
end

Then("the sheep entry names the Rambouillet ewe behind the assembly") do
  row = @result.rows.find { |entry| entry[0] == "sheep" }
  expect(row).to include("Rambouillet")
  expect(row).to include("female")
end

Then("it warns that the reference already carries R at codon 171") do
  expect(@result.notes.join(" ")).to include("codon 171")
end

# -- cattle, CVM -----------------------------------------------------------

When("I ask which base editor could restore valine 180") do
  @cvm_codon = @document.sequence.to_s.index("GCTGGCTCACAATTTGTAGGTCTCATGGCA") + 30
  @result = begin
    RbBioLab::Gui::DesignWindows.run(:base_editor, @document,
                                     { position: @cvm_codon, from: "T", to: "G" })
  rescue RbBioLab::Error => e
    e
  end
end

Then("no base editor is offered for that change") do
  rows = @result.respond_to?(:rows) ? @result.rows : []
  expect(rows).to be_empty
  expect(RbBioLab::Design::BaseEditor.for_change("T", "G")).to be_empty
end

When("I ask for pegRNAs at the same position instead") do
  @result = RbBioLab::Gui::DesignWindows.run(:prime_editor, @document,
                                             { position: @cvm_codon, from: "T", to: "G" })
end

Then("at least one pegRNA is offered with its primer binding site and template") do
  expect(@result.rows).not_to be_empty
  expect(@result.columns).to include("PBS")
end

# -- the refusal -----------------------------------------------------------

When("I ask for a founder plan in a human") do
  @result = begin
    stock_run(:founder, @document, { founder_route: "zygote_injection", species: "human" })
  rescue RbBioLab::UnknownComponentError => e
    e
  end
end

Then("the window refuses by name and names the species it does serve") do
  expect(@result).to be_a(RbBioLab::UnknownComponentError)
  expect(@result.message).to include("not a farm species")
  expect(@result.message).to include("cattle")
end
