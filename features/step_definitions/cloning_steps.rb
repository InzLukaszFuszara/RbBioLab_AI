# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

Donor = RbBioLab::Design::Donor
Cloning = RbBioLab::Cloning

Given("a locus with a coding sequence and a cut site") do
  @locus = RbBioLab::Sequence.new("ATGGCTGTGCTGACCGGCAAGTTCGAGCGT" * 40, id: "locus")
  @cds = 0...@locus.length
  @guide = RbBioLab::Design::GuideFinder.new.candidates(@locus)
                                        .find { |candidate| candidate.cut_site > 300 }
end

When("I design a donor for a single-base edit at the cut site") do
  @edit = Donor.substitution(position: @guide.cut_site + 8, to: "A")
  @plan = Donor.design(@locus, guide: @guide, edit: @edit)
end

Then("the donor has homology arms either side of the edit") do
  expect(@plan.left_arm.length).to be > 30
  expect(@plan.right_arm.length).to be > 30
  middle = @plan.length - @plan.left_arm.length - @plan.right_arm.length
  expect(middle).to eq((@guide.cut_site - @edit.position).abs + 1)
end

Then("the donor is ordered as a single-stranded oligo with a vendor line") do
  expect(@plan.format.name).to eq(:ssodn)
  expect(@plan.order).to match(/nt single-stranded oligo/)
end

Then("the plan says how the repaired allele is kept from being cut again") do
  expect(@plan.blocking).not_to be_empty
  expect(@plan.notes.join).to include("Blocking change")
end

When("I design a donor inside the coding sequence") do
  @edit = Donor.substitution(position: @guide.cut_site + 10, to: "A")
  @plan = Donor.design(@locus, guide: @guide, edit: @edit, cds: @cds)
end

Then("every blocking change leaves the translation untouched") do
  before = RbBioLab::CodonTable.translate(@locus.to_s)
  @plan.blocking.each do |block|
    after = @locus.to_s.dup.tap { |text| text[block.position] = block.to }
    expect(RbBioLab::CodonTable.translate(after)).to eq(before)
  end
end

Then("the plan says which codon each change belongs to") do
  expect(@plan.blocking.map(&:rationale).join).to match(/both encode/)
end

When("I design a donor that inserts two bases inside the coding sequence") do
  @plan = Donor.design(@locus, guide: @guide, cds: @cds,
                               edit: Donor.insertion(position: @guide.cut_site, sequence: "AT"))
end

Then("the plan warns that the reading frame shifts") do
  expect(@plan.warnings.join).to include("shifts the reading frame")
end

Given("a plasmid carrying a promoter, a reading frame and two cloning sites") do
  @plasmid = Cloning::Plasmid.new(
    "TAATACGACTCACTATAG" \
    "GAATTC#{"ATGGCTGTGCTGACCGGCAAGTTCGAGCGT" * 20}TAA" \
    "GGATCC#{"TTGCAACGACGTGCGC" * 30}",
    name: "pDemo"
  )
end

When("I annotate the construct") do
  @annotated = @plasmid.with_features(Cloning::Elements.annotate(@plasmid) +
                                      @plasmid.orfs(min_codons: 100))
end

Then("the map names the promoter and the reading frame") do
  labels = @annotated.features.map { |feature| feature.qualifiers["label"] }
  expect(labels).to include("T7 promoter")
  expect(labels.join).to match(/ORF \d+ aa/)
end

Then("the two cloning sites each cut the plasmid once") do
  expect(@plasmid.sites(:EcoRI).length).to eq(1)
  expect(@plasmid.sites(:BamHI).length).to eq(1)
end

When("I digest the construct with both enzymes") do
  @fragments = @plasmid.digest(:EcoRI, :BamHI)
end

Then("the fragments account for every base of the plasmid") do
  expect(@fragments.sum(&:length)).to eq(@plasmid.length)
end

Given("an insert flanked by the same two sites") do
  @insert = Cloning::Plasmid.new("GAATTC#{"ATGAAACCCGGGTTTACGTAC" * 12}GGATCC", circular: false)
end

When("I plan a restriction cloning") do
  @assembly = Cloning::Assembly.restriction(@plasmid, @insert, enzymes: %i[EcoRI BamHI])
end

Then("the product carries the insert and both sites are restored") do
  expect(@assembly).to be_assembled
  expect(@assembly.product.sites(:EcoRI).length).to eq(1)
  expect(@assembly.product.sites(:BamHI).length).to eq(1)
  core = "ATGAAACCCGGGTTTACGTAC" * 5
  both = [core, RbBioLab::Sequence.new(core).reverse_complement.to_s]
  expect(both.any? { |text| @assembly.product.to_s.include?(text) }).to be(true)
end

Then("the plan lists the bench protocol in order") do
  expect(@assembly.steps.map(&:order)).to eq((1..@assembly.steps.length).to_a)
end

When("I optimise a coding sequence away from two restriction sites") do
  @optimised = Cloning::CodonOptimiser.optimise("ATGGGATCCCTAGAATTCAAACTGTTATTGGGTTGA",
                                                avoid: %i[EcoRI BamHI])
end

Then("the protein is unchanged") do
  expect(@optimised).to be_protein_unchanged
end

Then("neither restriction site is left") do
  expect(@optimised.remaining_sites).to be_empty
end

When("I design PCR primers across the cut site") do
  @pair = Cloning::Primer.pair(@locus.to_s, around: @guide.cut_site)
end

Then("both primers melt within a degree or two of each other") do
  expect(@pair.tm_difference).to be < 2.0
end

Then("the product spans the cut site") do
  expect(@pair.product_start).to be < @guide.cut_site
  expect(@pair.product_stop).to be > @guide.cut_site
end

When("I export the construct as GenBank") do
  @annotated ||= @plasmid.with_features(Cloning::Elements.annotate(@plasmid))
  @genbank = RbBioLab::IO::Genbank.dump(RbBioLab::IO::Genbank.record_for(@annotated))
end

Then("the file reads back with the same sequence and the same features") do
  parsed = RbBioLab::IO::Genbank.parse(@genbank)
  expect(parsed.sequence.to_s).to eq(@annotated.to_s)
  expect(parsed.features.length).to eq(@annotated.features.length)
  expect(parsed).to be_circular
end

When("I export the construct as an order sheet") do
  item = RbBioLab::IO::OrderSheet.item(name: "pDemo", sequence: @plasmid.to_s)
  @sheet = RbBioLab::IO::OrderSheet.dump([item])
end

Then("the sheet names the scale and the purification") do
  header, row = @sheet.lines
  expect(header).to include("scale", "purification")
  expect(row).to include("sequence-verified").or include("standard")
end

When("I plan an excisable puromycin cassette") do
  @cassette = Cloning::Cassette.selection(marker: :PuroR, excisable: true)
end

Then("the cassette is flanked by the same recombinase site at both ends") do
  expect(@cassette.elements.first.part.name).to eq(@cassette.elements.last.part.name)
  expect(@cassette.elements.first.part.kind).to eq("protein_bind")
end

Then("the plan says it fits an AAV payload") do
  expect(@cassette.fits?(:aav)).to be(true)
end

Then("the plan says the bases are not loaded and names every part's source") do
  expect(@cassette).not_to be_assembled
  expect(@cassette.warnings.join).to include("planned but not assembled")
  expect(@cassette.attribution.length).to eq(@cassette.elements.map { |e| e.part.name }.uniq.length)
end

When("I plan a cassette with a CAG promoter, a fluorescent protein and a marker") do
  @cassette = Cloning::Cassette.build(promoter: :CAG, cds: :EGFP, linker: :T2A, marker: :NeoR,
                                      terminator: :bGH_polyA)
end

Then("the plan says it does not fit an AAV payload but fits a lentiviral one") do
  expect(@cassette.fits?(:aav)).to be(false)
  expect(@cassette.fits?(:lentivirus)).to be(true)
  expect(@cassette.warnings.join).to match(/an AAV payload leaves/)
end

When("I assess a sequence carrying a GC-rich hairpin") do
  stem = "GGCGGCGGCGGC"
  @report = Cloning::Structure.assess(
    "#{"AT" * 20}#{stem}TTTT#{RbBioLab::Sequence.new(stem).reverse_complement}#{"AT" * 20}"
  )
end

Then("the report calls it hard and names the hairpin") do
  expect(@report.difficulty).to eq(:hard)
  expect(@report.warnings.first).to match(/hairpin/)
end

Then("an ordinary coding sequence comes back clean") do
  expect(Cloning::Structure.assess("ATGGCTGTGCTGACCGGCAAGTTCGAGCGTTACCATGGACTTACCAGAT")).to be_clean
end

When("I draw the construct as a circular map") do
  @map = RbBioLab::Render::PlasmidMap.new(@plasmid, width: 400, height: 400).circular(min_codons: 100)
  @png = @map.render
end

Then("the map has an arc for the backbone, the features and each unique cutter") do
  expect(@map.arc_count).to be >= 1 + @plasmid.features.length + @plasmid.unique_cutters.length
  expect(@png.byteslice(1, 3)).to eq("PNG")
end
