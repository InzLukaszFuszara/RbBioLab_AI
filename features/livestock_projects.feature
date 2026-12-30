# SPDX-License-Identifier: CC-BY-SA-4.0
Feature: Five published farm-animal projects, run through the window
  As someone editing a disease or disease-susceptibility locus in a farm animal
  I want to run a published project through the application from the first
  window to the last
  So that I can see what the application answers where the authors already
  know what the answer was

  Each scenario works on the real locus of the paper it names, fetched from
  NCBI by tools/fetch_livestock_examples.rb and kept under examples/livestock
  with its provenance. The two disease alleles have no deposited sequence of
  their own and are derived there from the fetched reference by the single
  substitution the paper reports, which is recorded beside them.

  Background:
    Given the farm reference genomes are loaded

  # Burkard et al. 2017, PLoS Pathogens 13(2):e1006206. Two guides in the
  # flanking introns, exon 7 gone, the rest of CD163 still made.
  Scenario: Pig, PRRS — excising the exon that encodes one domain
    Given the window has the pig CD163 locus open
    When I plan the deletion between the published guides SL26 and SL28
    Then the deletion removes a whole number of codons
    And the junction the two ends would make is shown
    And an inversion of the same fragment is named among the outcomes
    And no rate is given for any of them

  Scenario: Pig — the first animals are founders, not a line
    When I ask what an injected zygote gives in the pig
    Then the answer says the founder is a mosaic
    And it asks for more than one tissue to be genotyped
    And it asks for transmission to the next generation before anything is a line
    And it gives no editing efficiency and no timetable

  # Koslova et al. 2020, PNAS 117(4):2108. One tryptophan removed from the
  # receptor, and resistance only in homozygotes.
  Scenario: Chicken, avian leukosis J — a donor that removes one codon
    Given the window has the chicken SLC9A1 locus open
    When I design a donor that removes the codon for tryptophan 38
    Then the donor reads through the deletion without that codon
    And the donor is offered as a single-stranded oligo
    And the answer says how long the arms are

  Scenario: Chicken — the edited cells are characterised before any bird exists
    When I ask what edited primordial germ cells give in the chicken
    Then the answer says the cells are genotyped before any animal exists
    And it says the founder is a germ-line chimaera that must be bred

  # Shuster et al. 1992, PNAS 89:9225. The allele is a single base, and so is
  # the correction; what decides the design is what sits beside it.
  Scenario: Cattle, BLAD — correcting one base, and the bystander beside it
    Given the window has the derived bovine BLAD allele open
    When I ask which base editor could restore aspartate 128
    Then only cytosine editors are offered, each with a guide on the minus strand
    And one bystander is reported in the same window
    And the answer says the bystander has to be checked against the protein

  Scenario: Cattle, BLAD — how common the allele is, and in which population
    When I ask for the published carrier surveys of the BLAD allele
    Then each survey is reported with its breed, its country and its source
    And the answer says a carrier frequency and an allele frequency are different numbers
    And no single prevalence is given for the allele

  Scenario: Cattle, BLAD — my own genotype counts, over their denominator
    When I give my own counts of 184 reference animals and 16 carriers
    Then the carrier frequency is reported as 8 per cent of 200 animals
    And the allele frequency is reported as 0.04
    And the answer says Hardy-Weinberg assumes random mating, which a breed does not

  # The ovine PRNP haplotypes. The reference assembly carries R171 itself,
  # which is what makes this the haplotype project.
  Scenario: Sheep, scrapie — the variant that sits inside the guide
    Given the window has the ovine PRNP transcript open
    When I check the guide that nicks beside codon 171 against the codons that segregate
    Then codon 171 is reported inside the seed of that guide
    And codons 136 and 154 are reported outside the protospacer
    And the answer says the reference is one animal

  Scenario: Sheep — the reference genome already carries the resistant residue
    When I ask the window for the farm reference genomes
    Then the sheep entry names the Rambouillet ewe behind the assembly
    And it warns that the reference already carries R at codon 171

  # Thomsen et al. 2006, Genome Research 16:97. The correction is a
  # transversion, which is where base editing stops and prime editing starts.
  Scenario: Cattle, complex vertebral malformation — a correction base editing cannot make
    Given the window has the derived bovine CVM allele open
    When I ask which base editor could restore valine 180
    Then no base editor is offered for that change
    When I ask for pegRNAs at the same position instead
    Then at least one pegRNA is offered with its primer binding site and template

  Scenario: Every livestock window refuses a species it does not serve
    When I ask for a founder plan in a human
    Then the window refuses by name and names the species it does serve
