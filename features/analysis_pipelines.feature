# SPDX-License-Identifier: CC-BY-SA-4.0
Feature: The workflows, and the database nobody builds
  As someone analysing an edited sample
  I want the search database to contain the sequences the edit created
  So that the edited region is searched for rather than silently missed

  Scenario: The database says what absence from it means
    Given a reference proteome I downloaded and the predicted edit products
    When I build the search database
    Then the answer says a peptide absent from the database cannot be identified
    And the variant sequences are listed with where each came from
    And the answer gives the checksum the record has to name

  Scenario: A database holding the patient's alleles is their own data
    Given a reference proteome I downloaded and the patient's own alleles
    When I build the search database
    Then the answer says it stays in the local project store

  Scenario: A database of variants alone is refused as an answer
    Given the predicted edit products and no reference proteome
    When I build the search database
    Then the answer says every spectrum would be assigned to a variant

  Scenario: No program needing someone else's licence is on the default path
    When I ask for the proteomics route for data-dependent acquisition
    Then only Comet and Sage are offered for the search
    And the false discovery rate is controlled at three levels

  Scenario: A licensed program is named only where I said I have it
    When I ask for that route and say I have licensed MSFragger
    Then MSFragger is in the route
    And the answer says it is there because I said I licensed it

  Scenario: A workflow lists the decisions that change its answer
    When I ask for the peaks workflow
    Then the normalisation is listed as a decision rather than a default
    And the answer says these files are a workflow and not a run

  Scenario: An image named by tag is not a pinned image
    When I check a run record whose container is named by tag
    Then the record is reported as incomplete
    And the answer says the tag can be moved after the run
