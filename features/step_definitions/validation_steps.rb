# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

AMPLICON = "ACGTTGCAACCGGTTACGATCGATCGGATCCAATTGGCCATTACGGACTTGCAATTGGCCAAGGTTCCAAGG"
CUT = 30

def amplicon_reads(counts)
  counts.flat_map { |bases, count| Array.new(count) { bases } }
end

Given("an amplicon sequenced after an edit") do
  deletion = AMPLICON[0, 28] + AMPLICON[31..]
  insertion = "#{AMPLICON[0, 30]}T#{AMPLICON[30..]}"
  far = AMPLICON[0, 60] + AMPLICON[63..]
  @reads = amplicon_reads({ AMPLICON => 600, deletion => 200, insertion => 100, far => 100 })
end

Given("an amplicon sequenced after an edit with a donor") do
  @donor = "#{AMPLICON[0, 30]}AAA#{AMPLICON[30..]}"
  deletion = AMPLICON[0, 28] + AMPLICON[31..]
  @reads = amplicon_reads({ AMPLICON => 500, @donor => 300, deletion => 200 })
end

Given("forty reads of an edited amplicon") do
  @reads = amplicon_reads({ AMPLICON => 30, AMPLICON[0, 28] + AMPLICON[31..] => 10 })
end

When("I analyse the reads against the amplicon") do
  @report = RbBioLab::Assay::Amplicon.analyse(@reads, amplicon: AMPLICON, cut_site: CUT)
end

When("I analyse the reads with the donor") do
  @report = RbBioLab::Assay::Amplicon.analyse(@reads, amplicon: AMPLICON, cut_site: CUT, donor: @donor)
end

Then("the rate comes with the number of reads it was measured on") do
  expect(@report.analysed).to eq(@reads.length)
  expect(@report.efficiency).to be_between(0.0, 1.0)
end

Then("only changes near the cut site are counted as editing") do
  expect(@report.modified).to eq(300)
end

Then("the indel spectrum says how many reads carried each length change") do
  expect(@report.spectrum).to eq({ -3 => 200, 1 => 100 })
end

Then("the reads matching the donor are counted as homology-directed repair") do
  expect(@report.hdr).to eq(300)
end

Then("the rest of the edited reads are counted as end joining") do
  expect(@report.nhej_fraction).to eq(0.2)
end

Then("the report says this is a pilot and not a rate") do
  expect(@report.warnings.first).to match(/this is a pilot, not a rate/)
end

Given("a control trace and a trace of an edited pool") do
  @control = trace_of(SANGER_SEQUENCE)
  @sample = mixed_trace(size: -2, fraction: 0.4, from: 40)
  @cut = 40
end

Given("a control trace and an edited trace that differ before the cut") do
  @control = trace_of(SANGER_SEQUENCE)
  @sample = mixed_trace(size: -2, fraction: 0.4, from: 0)
  @cut = 40
end

When("I decompose the edited trace against the control") do
  @result = RbBioLab::Assay::Tide.decompose(control: @control, sample: @sample,
                                            cut_base: @cut, range: (-5..5))
end

Then("the decomposition recovers the indel size and its fraction") do
  expect(@result.ranked.first.first).to eq(-2)
  expect(@result.efficiency).to be_within(0.05).of(0.4)
end

Then("the fit quality is reported beside the fractions") do
  expect(@result.fit).to be > 0.9
  expect(@result).to be_reliable
end

Then("RbBioLab AI says no fraction downstream means anything") do
  expect(@result).not_to be_reliable
  expect(@result.warnings.first).to match(/no downstream fraction here means anything/)
end

When("I quantify a T7E1 gel with both cleavage products") do
  @cleavage = RbBioLab::Assay::MismatchCleavage.quantify(parent: 1000.0, cleaved: [250.0, 250.0])
end

Then("the indel fraction follows from the reannealing model") do
  expect(@cleavage.indel_fraction)
    .to eq(RbBioLab::Assay::MismatchCleavage.indel_for(@cleavage.cleaved_fraction))
end

Then("the result says the assay cannot see an indel shared by every allele") do
  expect(@cleavage.warnings.last).to match(/cannot see an indel shared by every allele/)
end

Given("a GUIDE-seq table with an on-target site and two others") do
  @import = RbBioLab::Assay::EmpiricalOffTarget.parse(
    :guide_seq,
    "chromosome,start,strand,sequence,mismatches,reads,gene\n" \
    "chr11,5226000,+,GTAACGGCAGACTTCTCCTC,0,4200,HBB\n" \
    "chr2,118000,-,GTAACGGCAGACTTCTCCTA,1,320,BCL11A\n" \
    "chr7,900000,+,GTAACGGCAGACTTCTCAAA,3,40,\n",
    guide: "GTAACGGCAGACTTCTCCTC"
  )
end

When("I compare the measured sites against my predictions") do
  @comparison = RbBioLab::Assay::EmpiricalOffTarget.compare(
    @import, [{ sequence: "GTAACGGCAGACTTCTCCTA" }, { sequence: "GTAACGGCAGACTTCTGGGG" }]
  )
end

Then("the sites no prediction named are listed separately") do
  expect(@comparison[:unpredicted].map(&:locus)).to eq(["chr7:900001"])
  expect(@comparison[:unconfirmed].length).to eq(1)
end

Then("the assay's own blind spot is stated") do
  expect(@import.warnings.first).to match(/under-reports|misses nicks/)
end

Given("alignments carrying a long deletion and a translocation") do
  @alignments = Array.new(200) { { chromosome: "chr11", start: 5_226_000, stop: 5_226_200 } }
  @alignments += Array.new(12) do
    { chromosome: "chr11", start: 5_226_000, stop: 5_226_100, mate_start: 5_231_000 }
  end
  @alignments += Array.new(5) do
    { chromosome: "chr11", start: 5_226_010, mate_chromosome: "chr2", mate_start: 60_000 }
  end
end

When("I look for structural events around the cut site") do
  @structural = RbBioLab::Assay::Structural.detect(
    @alignments, cut_sites: [{ chromosome: "chr11", position: 5_226_050 }]
  )
end

Then("the long deletion is found") do
  expect(@structural.of(:large_deletion).first.reads).to eq(12)
end

Then("the report says an amplicon rate on this sample is an underestimate") do
  expect(@structural.warnings.first).to match(/is an underestimate/)
end

Given("expression of the p53 targets after an edit, with no response") do
  @expression = { "CDKN1A" => 1.0, "MDM2" => 1.05, "GADD45A" => 0.95 }
end

When("I assess the p53 response") do
  @p53 = RbBioLab::Assay::Response.p53(@expression)
end

Then("RbBioLab AI says to sequence TP53 before expanding the pool") do
  expect(@p53).not_to be_active
  expect(@p53.warnings.first).to match(/Sequence TP53/)
end

Given("a pool with three genotypes") do
  @pool = { "wt" => 40, "-3" => 35, "+1" => 25 }
end

When("I assess the mosaicism") do
  @mosaicism = RbBioLab::Assay::Response.mosaicism(@pool)
end

Then("RbBioLab AI says the phenotype belongs to the mixture") do
  expect(@mosaicism).not_to be_clonal
  expect(@mosaicism.warnings.first).to match(/belongs to the mixture/)
end

When("I summarise a readout with two replicates per group") do
  @summary = RbBioLab::Assay::Functional.summarise(edited: [2.0, 2.2], control: [1.0, 1.1])
end

Then("no p-value is reported and the effect size is given instead") do
  expect(@summary.warnings.first).to match(/no p-value is reported/)
  expect(@summary.effect_size).not_to be_nil
end
