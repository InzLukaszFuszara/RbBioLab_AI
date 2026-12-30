# SPDX-License-Identifier: CC-BY-SA-4.0
Feature: What is in the vial, and what the blood says afterwards
  As someone characterising a batch
  I want the measurement and what it does not establish
  So that nobody reads a complete panel as a release decision

  Scenario: No attribute is judged and no limit is printed
    When I ask for the quality attributes of an AAV preparation
    Then each attribute says what its measurement does not establish
    And the answer says no limit is set here
    And the answer says this is not a release decision

  Scenario: An attribute nobody measured is missing rather than passing
    When I ask for the quality attributes of an AAV preparation
    Then the unmeasured attributes are shown as not measured
    And the answer says an unmeasured attribute is missing and not passing

  Scenario: An impurity assay is shown with what it cannot see
    When I report an endotoxin measurement
    Then the assay's blind spot is on screen beside the result
    And the impurities nobody measured are listed

  Scenario: A sequence liability is a place to watch, not a defect
    Given the editor's protein sequence as a file of my own
    When I scan it for stability liabilities
    Then the answer says a motif is not a rate
    And the answer calculates no shelf life
    And the answer says the sites found are not defects

  Scenario: A complement sample reports its handling unless it is handled right
    When I plan the complement panel for a systemic infusion
    Then the answer says complement activates in the tube
    And the answer asks for the baseline before the infusion

  Scenario: A methylation clock stays a research readout
    When I plan the research panel
    Then the answer says a clock is not a biological age
    And every marker carries its evidence level

  Scenario: Durability is the interval it was measured over
    When I ask whether a methylation effect holds after 90 days in dividing cells
    Then the interval is in the answer as the claim itself
    And the word permanent is used only to deny it
    And the answer says redosing is limited by immunity
