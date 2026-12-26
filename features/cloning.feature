# SPDX-License-Identifier: CC-BY-SA-4.0
Feature: Donors and in-silico cloning
  As someone designing a repair template and the plasmid that carries it
  I want the donor, the map and the cloning reaction worked out on the real sequences
  So that what I order is what the bench will build

  Background:
    Given a locus with a coding sequence and a cut site

  Scenario: A donor is designed for a point edit
    When I design a donor for a single-base edit at the cut site
    Then the donor has homology arms either side of the edit
    And the donor is ordered as a single-stranded oligo with a vendor line
    And the plan says how the repaired allele is kept from being cut again

  Scenario: A blocking change never alters the protein
    When I design a donor inside the coding sequence
    Then every blocking change leaves the translation untouched
    And the plan says which codon each change belongs to

  Scenario: A frameshift inside the coding sequence is reported, not fixed quietly
    When I design a donor that inserts two bases inside the coding sequence
    Then the plan warns that the reading frame shifts

  Scenario: A construct is mapped and cut
    Given a plasmid carrying a promoter, a reading frame and two cloning sites
    When I annotate the construct
    Then the map names the promoter and the reading frame
    And the two cloning sites each cut the plasmid once
    When I digest the construct with both enzymes
    Then the fragments account for every base of the plasmid

  Scenario: An insert is cloned into a vector
    Given a plasmid carrying a promoter, a reading frame and two cloning sites
    And an insert flanked by the same two sites
    When I plan a restriction cloning
    Then the product carries the insert and both sites are restored
    And the plan lists the bench protocol in order

  Scenario: A coding sequence is rewritten without changing the protein
    When I optimise a coding sequence away from two restriction sites
    Then the protein is unchanged
    And neither restriction site is left

  Scenario: Primers are designed for an amplicon across the edit
    When I design PCR primers across the cut site
    Then both primers melt within a degree or two of each other
    And the product spans the cut site

  Scenario: A construct is exported for a vendor and for another tool
    Given a plasmid carrying a promoter, a reading frame and two cloning sites
    When I export the construct as GenBank
    Then the file reads back with the same sequence and the same features
    When I export the construct as an order sheet
    Then the sheet names the scale and the purification

  Scenario: A selection cassette is planned before any part is downloaded
    When I plan an excisable puromycin cassette
    Then the cassette is flanked by the same recombinase site at both ends
    And the plan says it fits an AAV payload
    And the plan says the bases are not loaded and names every part's source

  Scenario: A cassette too large for an AAV says so
    When I plan a cassette with a CAG promoter, a fluorescent protein and a marker
    Then the plan says it does not fit an AAV payload but fits a lentiviral one

  Scenario: A sequence that will be hard to synthesise is flagged
    When I assess a sequence carrying a GC-rich hairpin
    Then the report calls it hard and names the hairpin
    And an ordinary coding sequence comes back clean

  Scenario: The construct is drawn as a ring
    Given a plasmid carrying a promoter, a reading frame and two cloning sites
    When I draw the construct as a circular map
    Then the map has an arc for the backbone, the features and each unique cutter
