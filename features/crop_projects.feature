# SPDX-License-Identifier: CC-BY-SA-4.0
Feature: Five published crop projects, run through the window
  As someone editing a disease-susceptibility locus in a crop
  I want to run a published project through the application from the first
  window to the last
  So that I can see what the application answers where the authors already
  know what the answer was

  Each scenario works on the real locus of the paper it names, fetched from
  Ensembl Plants or NCBI by tools/fetch_crop_examples.rb and kept under
  examples/crops with its provenance. Nothing here is a made-up sequence: a
  scenario that passed against invented bases would say nothing about whether
  the application is right about a genome.

  Background:
    Given the crop reference genomes are loaded

  # Oliva et al. 2019, Nature Biotechnology 37:1344. The edit is in three
  # promoters, not in a gene.
  Scenario: Rice, bacterial blight — breaking a binding element in a promoter
    Given the window has the rice SWEET14 promoter open
    When I look for the published binding elements "TalC EBE" and "AvrXa7 EBE"
    Then both elements are found, each placed relative to the start site
    And at least one candidate guide cuts inside a binding element
    And the answer says a broken element is not a knocked-out gene
    And no expression change is predicted

  Scenario: Rice — a binding element from another promoter is reported as absent
    Given the window has the rice SWEET14 promoter open
    When I look for the "PthXo1 EBE" element published for SWEET11
    Then the element is reported as not in this sequence
    And the element that is present is still reported

  # Wang et al. 2014, Nature Biotechnology 32:947. Resistance needed all three
  # homoeologs knocked out, which is what the window has to say.
  Scenario: Wheat, powdery mildew — one spacer across three homoeologs
    Given the window has the three wheat TaMLO homoeologs
    When I compare the spacer "CAAGCGGCACAAGAACGCGC" against every copy
    Then all three copies are cut, each with a PAM this nuclease reads
    And the answer says it speaks only for the copies it was given
    And no editing efficiency is reported

  Scenario: Wheat — a copy the spacer would miss is named
    Given the window has the three wheat TaMLO homoeologs
    When one copy carries three changes under the spacer
    Then that copy is reported as mismatched and named among the misses
    And the design is not reported as complete

  Scenario: Wheat — the genome window says a wheat gene is three copies
    When I ask the window for the crop reference genomes
    Then wheat is listed as AABBDD with three copies
    And rice is listed as one copy

  # Nekrasov et al. 2017, Scientific Reports 7:482. Two guides, a defined
  # deletion, and a junction that had to be sequenced.
  Scenario: Tomato, powdery mildew — a deletion between two cuts
    Given the window has the tomato SlMlo1 locus open
    When I ask for pairs of guides between 40 and 60 bases apart in the first exon
    Then every pair offered removes between 40 and 60 bases
    And every cut offered is inside the first exon
    When I plan the deletion for the first pair
    Then the window gives the size the geometry leaves and the junction
    And the inversion is listed beside the deletion
    And no rate is given for the deletion allele

  # Gomez et al. 2019, Plant Biotechnology Journal 17:421. The same cut has
  # several consequences, and they are not the same knockout.
  Scenario: Cassava, brown streak disease — what a cut at nCBP-1 leaves
    Given the window has the cassava nCBP-1 locus open
    When I design guides on the locus
    Then candidates are ranked with their on-target and specificity scores
    When I ask what alleles a cut at position 300 would leave
    Then the alleles are listed with the consequence of each

  # Tripathi et al. 2019, Communications Biology 2:46. The target is an
  # integrated virus, and the reference the application can reach is an A
  # genome that does not contain it.
  Scenario: Banana, streak disease — the published guides, and the genome that is missing
    Given the window has the banana streak OL virus genome open
    When I look for the three published guides in the reference
    Then all three are found in the reference genome
    When I ask the window for the crop reference genomes
    Then banana names the B genome it cannot reach
    And the answer does not offer the A genome in its place

  Scenario: No crop command asks for a cell type or reaches a person
    Then none of the crop windows asks for a cell type
    And the crop module names no human biosample
