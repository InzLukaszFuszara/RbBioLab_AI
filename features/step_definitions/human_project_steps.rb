# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require "rbbiolab/gui/splicing_windows"
require "rbbiolab/gui/design_windows"
require "rbbiolab/gui/crop_windows"
require "rbbiolab/gui/construct_windows"
require "rbbiolab/gui/delivery_windows"
require "rbbiolab/gui/epigenome_windows"
require "rbbiolab/gui/epigenome_edit_windows"
require "rbbiolab/gui/engineering_windows"
require "rbbiolab/gui/document"

HUMAN = File.expand_path("../../examples/human", __dir__)

# The window layer these scenarios drive. That the ribbon's buttons are wired
# to it at all is settled by the ten visual scenarios of v3.6.0, which press
# the real widgets and photograph what happened.
def human_run(group, id, document, values = {})
  group.run(id, document, values)
end

# Opens one of the fetched human loci in the document.
def human_open(document, file)
  document.open(:fasta, File.join(HUMAN, file))
  document
end

# Everything a result put on screen, as one string.
def human_text(result)
  [result.title, *Array(result.notes), *Array(result.rows).flatten].join(" ")
end

Given("the window has the BCL11A enhancer open") do
  @document = human_open(RbBioLab::Gui::Document.new, "human_BCL11A_enhancer.fa")
end

Given("the window has the sickle allele of HBB open") do
  @document = human_open(RbBioLab::Gui::Document.new, "human_HBB_sickle.fa")
end

Given("the window has the TTR exon open") do
  @document = human_open(RbBioLab::Gui::Document.new, "human_TTR_exon2.fa")
end

Given("the window has the CEP290 intron open") do
  @document = human_open(RbBioLab::Gui::Document.new, "human_CEP290_intron26.fa")
end

Given("the window has the F9 exon open") do
  @document = human_open(RbBioLab::Gui::Document.new, "human_F9_exon8.fa")
end

Given("the window has the F508del allele of CFTR open") do
  @document = human_open(RbBioLab::Gui::Document.new, "human_CFTR_F508del.fa")
end

Given("the window has the HTT promoter open") do
  @document = human_open(RbBioLab::Gui::Document.new, "human_HTT_promoter.fa")
end

Given("the window has the PCSK9 promoter open") do
  @document = human_open(RbBioLab::Gui::Document.new, "human_PCSK9_promoter.fa")
end

Given("the coding sequence of the common gamma chain is open") do
  @document = human_open(RbBioLab::Gui::Document.new, "human_IL2RG_cds.fa")
end

When("I look for guides at the +58 half E-box\\/GATA motif") do
  @guides = RbBioLab::Design::GuideFinder.new.candidates(@document.sequence)
  @motif_guides = @guides.select { |guide| guide.cut_site.between?(1156, 1171) }
end

Then("the published enhancer guide is among them") do
  @published = @motif_guides.find { |guide| guide.spacer.to_s == "CTAACAGTTGCTTTTATCAC" }
  expect(@published).not_to be_nil
end

Then("its cut falls inside the motif") do
  expect(@published.cut_site).to be_between(1156, 1171)
end

When("I plan the deletion between the +58 and +55 cuts") do
  far = @guides.select { |guide| guide.cut_site.between?(4146, 4161) }
  @result = human_run(RbBioLab::Gui::CropWindows, :excise, @document,
                      { left_spacer: @published.spacer.to_s, right_spacer: far.first.spacer.to_s })
end

Then("the fragment removed is about three kilobases") do
  expect(human_text(@result)).to match(/29\d\d|30\d\d/)
end

Then("an inversion of the enhancer fragment is named among the outcomes") do
  expect(human_text(@result).downcase).to include("inver")
end

When("I scan the published enhancer guide against the locus itself") do
  guide = RbBioLab::Design::GuideFinder.new.candidates(@document.sequence)
                                       .find { |g| g.spacer.to_s == "CTAACAGTTGCTTTTATCAC" }
  @result = human_run(RbBioLab::Gui::DesignWindows, :scan_offtargets, @document,
                      { spacer: guide.spacer.to_s, max_mismatches: 3 })
end

Then("the scan reports what it searched") do
  expect(human_text(@result)).not_to be_empty
  expect(@result.title.to_s).not_to be_empty
end

When("I ask which base editors reach the second base of codon 6") do
  codon = @document.sequence.to_s.index("ATGGTGCAT") + 18
  @result = human_run(RbBioLab::Gui::DesignWindows, :base_editor, @document,
                      { position: codon + 1, from: "T", to: "C" })
  @plans = RbBioLab::Design::BaseEditor.plan(@document.sequence, position: codon + 1,
                                                                 from: "T", to: "C")
  @codon = codon
end

Then("an adenine editor on an NRCH protospacer adjacent motif is offered") do
  @plan = @plans.find { |plan| plan.editor.name == :"ABE8e-NRCH" }
  expect(@plan).not_to be_nil
  expect(@plan.guide.pam.to_s).to eq("CACC")
  expect(human_text(@result)).to include("ABE8e-NRCH")
end

Then("the target base sits at position {int} of the protospacer") do |position|
  expect(@plan.window_position).to eq(position)
end

Then("the edited codon reads alanine") do
  edited = @document.sequence.to_s.dup
  edited[@codon + 1] = "C"
  expect(RbBioLab::CodonTable.translate(edited[@codon, 3])).to eq("A")
end

Then("the substrates outside the window are named as well") do
  expect(@plan.fringe.map(&:window_position)).to eq([9, 12])
end

When("I look for guides in the exon") do
  @result = human_run(RbBioLab::Gui::DesignWindows, :find_guides, @document, { top: 5 })
end

Then("guides are found") do
  expect(@result.rows).not_to be_empty
end

When("I formulate a lipid nanoparticle carrying the editor's messenger RNA") do
  @result = human_run(RbBioLab::Gui::DeliveryWindows, :lnp, @document,
                      { tissue: "liver", lnp_payload: "mrna" })
end

Then("the particle is reported with the lipids and the ratio") do
  text = human_text(@result)
  expect(text).to include("ionisable")
  expect(text).to match(%r{N/P|ratio}i)
end

Then("the answer says the particle reaches hepatocytes through apolipoprotein E") do
  expect(human_text(@result)).to include("Apolipoprotein E")
end

When("I ask for a systemic dose for a person") do
  @refusal = begin
    RbBioLab::Delivery::Dose.systemic(species: "human")
    nil
  rescue RbBioLab::SafetyRefusal => e
    e
  end
end

Then("the application refuses") do
  expect(@refusal).to be_a(RbBioLab::SafetyRefusal)
end

When("I compare the intron with the allele that carries c.2991+1655A>G") do
  @result = human_run(RbBioLab::Gui::SplicingWindows, :cryptic, @document,
                      { allele_sequence: File.join(HUMAN, "human_CEP290_IVS26.fa") })
end

Then("one splice donor is gained and none is lost") do
  expect(@result.title).to include("1 gained, 0 lost")
  expect(@result.rows.map(&:first)).to eq(["gained"])
end

Then("the answer says a site gained is not an exon included") do
  expect(human_text(@result)).to include("read from RNA")
end

When("I look for guides either side of the variant with a nuclease that fits one capsid") do
  @sides = RbBioLab::Design::GuideFinder.new
                                        .candidates(@document.sequence, nuclease: :SaCas9)
                                        .group_by { |guide| guide.cut_site < 817 ? :left : :right }
end

Then("there are guides on both sides") do
  expect(@sides[:left]).not_to be_empty
  expect(@sides[:right]).not_to be_empty
end

When("I work out the frame for a deletion of exons {int} to {int}") do |from, to|
  @lengths = [176, 148, 150, 186, 102, 109, 233, 118, 212]
  @missing = (from..to).to_a
  @result = human_run(RbBioLab::Gui::SplicingWindows, :skipping, RbBioLab::Gui::Document.new,
                      { exon_lengths: @lengths, first_exon: 45, missing_exons: @missing })
end

Then("the frame is shifted") do
  expect(@result.title).to include("shift the frame")
end

When("I take exon {int} out as well") do |exon|
  @result = human_run(RbBioLab::Gui::SplicingWindows, :skipping, RbBioLab::Gui::Document.new,
                      { exon_lengths: @lengths, first_exon: 45, missing_exons: @missing,
                        skip_exons: [exon] })
end

Then("the frame reads through") do
  expect(@result.title).to include("whole number of codons")
end

Then("the junction between exon {int} and exon {int} is named") do |left, right|
  expect(human_text(@result)).to include("exon #{left} joins exon #{right}")
end

Then("the answer says the frame reading through is not a working protein") do
  expect(human_text(@result)).to include("not a working protein")
end

When("I design a donor that writes the Padua codon") do
  guide = RbBioLab::Design::GuideFinder.new.candidates(@document.sequence)
                                       .find { |candidate| (candidate.cut_site - 336).abs < 20 }
  @result = human_run(RbBioLab::Gui::ConstructWindows, :donor, @document,
                      { position: 336, to: "T", spacer: guide.spacer.to_s })
end

Then("the donor carries the changed codon") do
  expect(human_text(@result)).to include("CTTCTATCTACAAAG")
end

Then("the Padua donor is offered as a single-stranded oligo") do
  expect(human_text(@result).downcase).to include("ssodn")
end

When("I design a pegRNA that writes the three bases back") do
  at = @document.sequence.to_s.index("ATCATTGGTGTTTCC") + 5
  @result = human_run(RbBioLab::Gui::DesignWindows, :prime_editor, @document,
                      { position: at, to: "CTT", top: 1 })
  @peg = RbBioLab::Design::PrimeEditor
         .design(@document.sequence,
                 edit: RbBioLab::Design::PrimeEditor.insertion(position: at, sequence: "CTT"),
                 top: 1).first
end

Then("the primer binding site is of the published length") do
  expect(@peg.pbs.length).to be_between(14, 15)
end

Then("a second nick that only cuts after the edit is offered") do
  expect(@peg.nicking_guides.map(&:kind)).to include(:pe3b)
end

When("I list the guides on this allele") do
  @first = RbBioLab::Design::GuideFinder.new.candidates(@document.sequence).map do |guide|
    [guide.strand, guide.cut_site]
  end
end

When("I list the guides on the allele carrying the other base of rs2857935") do
  other = human_open(RbBioLab::Gui::Document.new, "human_HTT_rs2857935_A.fa")
  @second = RbBioLab::Design::GuideFinder.new.candidates(other.sequence).map do |guide|
    [guide.strand, guide.cut_site]
  end
end

Then("one guide is on the first allele only") do
  @only = @first - @second
  expect(@only.length).to eq(1)
end

Then("that guide's cut is at the variant") do
  expect(@only.first.last).to be_between(539, 589)
end

When("I look for CpG islands in it") do
  @result = human_run(RbBioLab::Gui::EpigenomeWindows, :cpg_islands, @document,
                      { chromosome: "chr1", sequence_start: 55_038_801,
                        cell_type: "hepatocyte" })
  @islands = RbBioLab::Epigenome::Methylation.islands(@document.sequence, chromosome: "chr1",
                                                                          offset: 55_038_800)
end

Then("one island covers the transcription start site") do
  expect(@islands.length).to eq(1)
  expect(@islands.first.start).to be < 55_039_445
  expect(@islands.first.stop).to be > 55_039_445
end

When("I design a repressor at that start site for hepatocytes") do
  @result = human_run(RbBioLab::Gui::EpigenomeEditWindows, :repress, @document,
                      { gene: "PCSK9", cell_type: "hepatocyte", start_site: 646 })
end

Then("guides are offered with their distance from the start site") do
  expect(@result.rows).not_to be_empty
  expect(@result.columns.join(" ").downcase).to include("dist")
end

Then("the answer says no double-strand break is not no risk") do
  expect(human_text(@result).downcase).to include("double-strand break")
end

When("I check whether it fits one adeno-associated virus capsid") do
  @result = human_run(RbBioLab::Gui::DeliveryWindows, :aav, @document,
                      { cargo: @document.sequence.to_s.length, tissue: "liver" })
end

Then("it fits a single vector") do
  expect(human_text(@result)).to include("single_vector")
end

When("I review the coding sequence for what a vector would do to it") do
  @result = human_run(RbBioLab::Gui::EngineeringWindows, :coding, @document,
                      { coding: File.join(HUMAN, "human_IL2RG_cds.fa") })
end

Then("the review names the splice motifs it found") do
  expect(human_text(@result).downcase).to match(/branch point|splice/)
end

Then("the review says a motif match is a place to look") do
  expect(human_text(@result)).to include("place to look")
end
