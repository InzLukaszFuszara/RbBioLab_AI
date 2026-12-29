# SPDX-License-Identifier: CC-BY-SA-4.0
Feature: Which experiment would settle the question
  As someone planning the validation of an edit
  I want each assay shown with what it cannot settle
  So that I do not read an assay's silence as an answer

  Scenario: Every assay is shown with what it cannot settle
    When I ask which assays this application knows
    Then each assay says what it cannot settle
    And each assay says how much material it needs
    And the answer says an assay's silence is not an answer

  Scenario: ChIP-seq against dCas9 is the direct map of where the effector bound
    When I ask which assays this application knows
    Then the answer names ChIP-seq against dCas9 as the direct map of binding
    And it says binding does not establish that the effect followed

  Scenario: A plan without a single-cell assay is told what it will average over
    When I plan a validation with ATAC-seq and whole-genome bisulfite sequencing
    Then the answer says a population mean hides a mosaic

  Scenario: Short reads are not offered as an alternative to long reads
    When I plan the run that phases an edited allele with its methylation
    Then the answer says short reads cannot phase an edit with its methylation
    And the coverage is counted per allele rather than per locus

  Scenario: A small subclone is a cell-culture problem before it is a sequencing one
    When I plan that run for an edit present in a twentieth of the cells
    Then the answer asks for more coverage at the locus
    And the answer says sorting the cells first may be cheaper

  Scenario: A targeted assay that cannot see the edited region says so
    Given a protein whose edited region has no lysine or arginine near it
    When I ask whether a tryptic assay would see the edit
    Then the answer says the assay would report both proteins identically
    And the answer offers a protease that would see the region

  Scenario: A bulk mean is never presented as a statement about a cell
    When I read a bulk measurement of half
    Then several distributions consistent with it are shown
    And the answer says a mean is not a statement about any cell
