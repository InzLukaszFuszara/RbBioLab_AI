# SPDX-License-Identifier: CC-BY-SA-4.0
Feature: One chain, and the places the measurements disagree
  As someone who has measured an edit at several levels
  I want the disagreements between them named
  So that I act on what the chain says rather than on one level

  Scenario: An edit with no change in protein gets a sentence
    When I put an edit in most molecules and an unchanged protein on the chain
    Then the answer names decay, half-life and peptide coverage as the three explanations
    And the answer sends me to the peptide coverage first

  Scenario: Levels that agree are not a demonstration of the chain
    When I put a fallen transcript and an equally fallen protein on the chain
    Then the answer says the levels agree
    And the answer says that is consistent with the chain rather than a demonstration of it

  Scenario: A level nobody measured is shown as a gap
    When I put only a protein measurement on the chain
    Then the unmeasured levels are shown as unmeasured
    And no level is filled in from the one above it

  Scenario: Without phasing there is no allele to attribute anything to
    When I give two allele readings without saying the reads were phased
    Then the answer says there is no allele to attribute this to
    And the answer warns that mapping bias looks the same

  Scenario: Durability needs three levels in parallel
    When I plan durability at one level and one time point
    Then the answer says it is not enough for a durability answer
    And the answer says durability at one level is durability of that level

  Scenario: A series where one level holds and another moves is the finding
    When I read a series where the mark held and the transcript recovered
    Then the answer says the levels diverge
    And the answer says the level that held is no longer evidence

  Scenario: No threshold is fitted for a person
    When I ask for the protein threshold in a human system
    Then the window refuses it
    And the refusal says it is the no-human-dose rule under another name
