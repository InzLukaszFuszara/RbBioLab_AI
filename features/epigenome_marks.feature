# SPDX-License-Identifier: CC-BY-SA-4.0
Feature: A mark can be written or erased, and what else it touches is said
  As someone changing the chromatin itself rather than recruiting machinery
  I want to be told how durable the change is and what else is inside it
  So that I do not read a one-gene design into a multi-gene intervention

  Scenario: Durability is reported as the interval it was measured over
    When I list the writers and erasers
    Then each one says how long its effect was measured over
    And nothing in the answer calls a silencing permanent

  Scenario: Heritable means through cell division, not between people
    When I list the writers and erasers
    Then the answer says heritable means mitotic, not inherited by anyone's children

  Scenario: The genes inside a mark's spread are listed without being asked for
    Given a promoter sequence with a neighbouring gene 400 nt away in "k562"
    When I plan a methylation mark at the promoter
    Then the neighbouring gene is listed as inside the intervention
    And the answer says the spread is an estimate rather than a prediction

  Scenario: A methylation design says how many CpGs it has to work with
    Given a promoter sequence with a neighbouring gene 400 nt away in "k562"
    When I plan a methylation mark at the promoter
    Then the answer counts the CpGs in reach
    And the number of sites the effect would need is marked as inferred

  Scenario: Targeting a boundary lists every gene in the domain
    Given a contact domain holding three genes in "k562"
    When I ask what targeting the boundary means
    Then every gene in the domain is listed
    And the answer says this is not a single-gene intervention

  Scenario: Binding is not scored with the nuclease model
    Given a reference sequence and a spacer in "k562"
    When I scan for the sites a dead Cas protein would bind
    Then the answer says a nuclease specificity score is the wrong model here
    And the answer says a count of sites is not a measurement of occupancy

  Scenario: A germline context is refused for a mark as well
    Given a promoter sequence with a neighbouring gene 400 nt away in "zygote"
    When I plan a methylation mark at the promoter
    Then the mark design is refused as germline editing
