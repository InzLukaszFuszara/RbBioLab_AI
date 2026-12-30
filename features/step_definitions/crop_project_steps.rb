# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require "rbbiolab/gui/crop_windows"
require "rbbiolab/gui/document"

CROPS = File.expand_path("../../examples/crops", __dir__)

# The window layer these scenarios drive, and the document it works on. The
# windows are what the ribbon's buttons run; that the buttons are wired to them
# at all is settled by the five crop visual scenarios, which press the real
# widgets and photograph what happened.
def crop_run(id, document, values = {})
  RbBioLab::Gui::CropWindows.run(id, document, values)
end

# Opens one of the fetched crop loci in the document.
def crop_open(document, file)
  document.open(:fasta, File.join(CROPS, file))
  document
end

Given("the crop reference genomes are loaded") do
  @genomes = RbBioLab::Crop::Genomes.all
  expect(@genomes).not_to be_empty
  @document = RbBioLab::Gui::Document.new
end

Given("the window has the rice SWEET14 promoter open") do
  crop_open(@document, "rice_SWEET14_promoter.fa")
end

Given("the window has the tomato SlMlo1 locus open") do
  crop_open(@document, "tomato_SlMlo1.fa")
end

Given("the window has the cassava nCBP-1 locus open") do
  crop_open(@document, "cassava_nCBP1.fa")
end

Given("the window has the banana streak OL virus genome open") do
  crop_open(@document, "banana_BSOLV_genome.fa")
end

Given("the window has the three wheat TaMLO homoeologs") do
  @copies = { "5A" => File.join(CROPS, "wheat_TaMLO_A1.fa"),
              "4B" => File.join(CROPS, "wheat_TaMLO_B1.fa"),
              "4D" => File.join(CROPS, "wheat_TaMLO_D1.fa") }
  crop_open(@document, "wheat_TaMLO_A1.fa")
end

# -- rice ------------------------------------------------------------------

When("I look for the published binding elements {string} and {string}") do |one, other|
  published = { one => "CATGCATGTCAGCAGCTGGTCAT", other => "ATAAACCCCCTCCAACCAGGTGCTAA" }
  @result = crop_run(:binding_elements, @document,
                     { elements: published, start_site: 1501 })
end

Then("both elements are found, each placed relative to the start site") do
  expect(@result.title).to start_with("2 of 2 elements found")
  expect(@result.notes.grep(/from the start site/).length).to eq(2)
end

Then("at least one candidate guide cuts inside a binding element") do
  expect(@result.rows).not_to be_empty
  expect(@result.columns).to include("ELEMENT")
end

Then("the answer says a broken element is not a knocked-out gene") do
  expect(@result.notes.join(" ")).to include("not a gene knocked out")
end

Then("no expression change is predicted") do
  expect(@result.notes.join(" ")).to include("No expression is predicted")
  expect(@result.rows.flatten.join(" ")).not_to match(/fold|% expression/)
end

When("I look for the {string} element published for SWEET11") do |name|
  @result = crop_run(:binding_elements, @document,
                     { elements: { name => "GCATCTCCCCCTACTGTACACCAC",
                                   "TalC EBE" => "CATGCATGTCAGCAGCTGGTCAT" } })
end

Then("the element is reported as not in this sequence") do
  expect(@result.notes.join(" ")).to include("PthXo1 EBE: not in the open sequence")
end

Then("the element that is present is still reported") do
  expect(@result.title).to start_with("1 of 2 elements found")
  expect(@result.notes.join(" ")).to include("TalC EBE: at")
end

# -- wheat -----------------------------------------------------------------

When("I compare the spacer {string} against every copy") do |spacer|
  @result = crop_run(:homoeologs, @document, { spacer: spacer, gene_copies: @copies })
end

Then("all three copies are cut, each with a PAM this nuclease reads") do
  expect(@result.rows.length).to eq(3)
  expect(@result.rows.map { |row| row[1] }).to all(eq("cuts"))
  expect(@result.rows.map(&:last)).to all(match(/\A[ACGT]GG\z/))
end

Then("the answer says it speaks only for the copies it was given") do
  expect(@result.notes.join(" ")).to include("not a copy that does not exist")
end

Then("no editing efficiency is reported") do
  expect(@result.notes.join(" ")).to include("No editing efficiency")
  expect(@result.columns).not_to include("EFFICIENCY")
end

When("one copy carries three changes under the spacer") do
  altered = Tempfile.new(["wheat_B_altered", ".fa"])
  text = RbBioLab::IO::Fasta.read(@copies["4B"]).first.to_s
  altered.write(">altered\n#{text.sub("CAAGCGGCACAAGAACGCGCTGG", "CAAGTGGCACTAGATCGCGCTGG")}\n")
  altered.close
  @result = crop_run(:homoeologs, @document,
                     { spacer: "CAAGCGGCACAAGAACGCGC",
                       gene_copies: @copies.merge("4B" => altered.path) })
end

Then("that copy is reported as mismatched and named among the misses") do
  row = @result.rows.find { |entry| entry.first == "4B" }
  expect(row[1]).to eq("mismatched")
  expect(row[2].to_i).to be >= 3
  expect(@result.title).to include("misses 4B")
end

Then("the design is not reported as complete") do
  expect(@result.title).not_to include("every copy given is cut")
end

When("I ask the window for the crop reference genomes") do
  @result = crop_run(:crop_genomes, @document)
end

Then("wheat is listed as AABBDD with three copies") do
  row = @result.rows.find { |entry| entry.first == "bread wheat" }
  expect(row[2]).to eq("AABBDD")
  expect(row[3]).to eq("3")
end

Then("rice is listed as one copy") do
  expect(@result.rows.find { |entry| entry.first == "rice" }[3]).to eq("1")
end

# -- tomato ----------------------------------------------------------------

When("I ask for pairs of guides between {int} and {int} bases apart in the first exon") do |from, to|
  # Exon 1 of MLO1 begins at the start codon, 491 bases into the fetched
  # region, and encodes the first 32 residues of NP_001234814.1.
  @exon = 480..620
  @result = crop_run(:excise, @document,
                     { deletion: "#{from}-#{to}", start: @exon.first, stop: @exon.last, top: 10 })
end

Then("every cut offered is inside the first exon") do
  @result.rows.each do |row|
    plan = crop_run(:excise, @document, { left_spacer: row[1], right_spacer: row[3] })
    cuts = plan.title[/cuts at (\d+) and (\d+)/, 0].scan(/\d+/).map(&:to_i)
    expect(cuts).to all(be_between(@exon.first - 1, @exon.last - 1))
  end
end

Then("every pair offered removes between {int} and {int} bases") do |from, to|
  expect(@result.rows).not_to be_empty
  expect(@result.rows.map { |row| row.first.to_i }).to all(be_between(from, to))
end

When("I plan the deletion for the first pair") do
  first = @result.rows.first
  @result = crop_run(:excise, @document,
                     { left_spacer: first[1], right_spacer: first[3] })
end

Then("the window gives the size the geometry leaves and the junction") do
  expect(@result.title).to match(/\A\d+ bp removed between cuts at \d+ and \d+/)
  expect(@result.lines.join(" ")).to include("Junction after a clean join")
end

Then("the inversion is listed beside the deletion") do
  expect(@result.lines.join(" ")).to include("opposite orientation")
end

Then("no rate is given for the deletion allele") do
  expect(@result.notes.join(" ")).to include("No rate is given")
end

# -- cassava ---------------------------------------------------------------

When("I design guides on the locus") do
  @result = RbBioLab::Gui::DesignWindows.run(:find_guides, @document, top: 5)
end

Then("candidates are ranked with their on-target and specificity scores") do
  expect(@result.rows.length).to eq(5)
  expect(@result.columns).to include("ON-TGT", "SPEC")
end

When("I ask what alleles a cut at position {int} would leave") do |position|
  @result = RbBioLab::Gui::ConsequenceWindows.run(
    :alleles, @document,
    { fasta: File.join(CROPS, "cassava_nCBP1.fa"), cut_site: position, top: 5 }
  )
end

Then("the alleles are listed with the consequence of each") do
  expect(@result.rows).not_to be_empty
  expect(@result.columns).to include("CLASS", "DECAY")
end

# -- banana ----------------------------------------------------------------

When("I look for the three published guides in the reference") do
  @result = crop_run(:binding_elements, @document,
                     { elements: { "ORF1 guide" => "TTGAGCAAAGAAGACGTTG",
                                   "ORF2 guide" => "GCTGGAACAACTGGTGACT",
                                   "ORF3 guide" => "ATGGAGTTCATATGATCAT" } })
end

Then("all three are found in the reference genome") do
  expect(@result.title).to start_with("3 of 3 elements found")
end

Then("banana names the B genome it cannot reach") do
  row = @result.rows.find { |entry| entry.first.include?("banana") }
  expect(row.last).to start_with("missing:")
  expect(@result.notes.join(" ")).to include("Musa balbisiana")
end

Then("the answer does not offer the A genome in its place") do
  expect(@result.notes.join(" ")).to include("The reference is an A genome")
end

# -- what the module never does -------------------------------------------

Then("none of the crop windows asks for a cell type") do
  asked = RbBioLab::Gui::CropWindows::ASKS.values.flat_map { |ask| ask[:keys] }
  expect(asked).not_to include(:cell_type)
end

Then("the crop module names no human biosample") do
  text = RbBioLab::Crop::Genomes.all.map { |genome| genome.to_h.to_s }.join(" ")
  expect(text).not_to match(/patient|human|HSPC|hepatocyte/i)
end
