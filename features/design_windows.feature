# SPDX-License-Identifier: CC-BY-SA-4.0
Feature: The design commands have windows
  As a user designing an edit in the window
  I want the ribbon's design commands to ask for what they need and answer
  So that I do not have to leave for the command line in the middle of the work

  Background:
    Given the window has the example target sequence open

  Scenario: The target context says what these cells can and cannot do
    When I ask for the target context of "hspc"
    Then it says whether homology-directed repair is available there

  Scenario: A germline context is refused, and shown as a refusal
    When I ask for the target context of "zygote"
    Then the answer is a refusal, and it says the cell type is germline

  Scenario: An uncertain mechanism is a verdict, not a blank
    When I classify a missense variant in "HBB" with no functional evidence
    Then the verdict is "uncertain" and the sentences behind it are shown

  Scenario: The guide designer ranks candidates and leaves them for the next command
    When I design the guides, keeping the best 5
    Then 5 candidates are shown with their on-target and specificity scores
    And the answer names the scoring model that ranked them
    And the window holds those candidates for the next command

  Scenario: An off-target scan reports the bulge beside the mismatches
    When I scan the open sequence for the best candidate
    Then every hit is reported with its bulge as well as its mismatches

  Scenario: A substitution no base editor can make is sent to prime editing
    When I ask for a base editor that writes a base no editor writes
    Then it says to try prime editing instead

  Scenario: Only a genome scan leaves the main loop
    When no genome is open
    Then the off-target scan runs in the window
    When a genome is open
    Then the off-target scan runs off the main loop, where it can be cancelled
