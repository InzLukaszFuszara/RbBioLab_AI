# SPDX-License-Identifier: CC-BY-SA-4.0
Feature: Whether the immune system will recognise what is delivered
  As someone delivering a bacterial enzyme into a person's cells
  I want the published measurements and an honest peptide list
  So that I do not mistake a binding score for an immune response

  Scenario: No binding score is invented where no predictor is installed
    Given the editor's protein sequence from my own file
    When I ask for its epitope map
    Then the answer says no predictor is installed
    And the answer names MHCflurry as Apache-2.0 and NetMHCpan as not redistributable
    And the answer says a peptide is not an epitope

  Scenario: Pre-existing immunity is reported study by study
    When I ask what the population already carries against SpCas9
    Then the published figures are shown with the assay that produced each
    And the answer says the figures disagree
    And the answer says this is not an eligibility rule

  Scenario: The peptides the edit created are marked at the junction
    Given an edited product and a reference proteome I downloaded
    When I ask which peptides are novel
    Then the peptides spanning the junction are marked
    And the answer says a sequence the body never made has no tolerance against it

  Scenario: Removing an epitope is offered, never applied
    Given the editor's protein sequence from my own file
    When I ask how to remove one of its epitopes
    Then the substitutions are listed with what each does to the protein
    And the answer says none of them has been applied
    And the answer says epitope removal and function pull against each other

  Scenario: A peptide not found in the ligandome is not reported as absent
    When I read a ligandome result that is missing one predicted peptide
    Then the answer says it was not found rather than that it was not presented
    And the answer says what would be needed to settle it
