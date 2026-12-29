# SPDX-License-Identifier: CC-BY-SA-4.0
Feature: The notebook commands have windows
  As a user keeping a record of what was done
  I want the ribbon's notebook commands to answer in the window
  So that the record says what it can stand behind and no more

  Scenario: A protocol version carries the digest an experiment records
    When I open a protocol of two steps in the window
    Then the steps are listed
    And it says an experiment records the version's digest

  Scenario: Stock is the sum of its movements
    When I add 100 ul of "Cas9" to the freezer
    And I take 30 ul of it for an experiment
    Then 70 ul is left, counted from the movements

  Scenario: Passages are counted in doublings, not in splits
    When I split a sample 1 to 4 twice
    Then the doublings since the thaw are shown, from the split ratios

  Scenario: The pipeline writer executes nothing
    When I write an amplicon pipeline
    Then the files are written
    And the answer says nothing was executed

  Scenario: A seal shows a change without naming who made it
    When I seal the open project's audit trail
    Then the digest is shown
    And it says the seal does not say who wrote the file

  Scenario: A tampered trail is reported as broken
    When I seal the trail and then change an entry
    Then verifying it reports the chain as broken
