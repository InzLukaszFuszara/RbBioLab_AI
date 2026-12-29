# SPDX-License-Identifier: CC-BY-SA-4.0
Feature: The delivery commands have windows
  As a user planning how an editor reaches its cells
  I want the ribbon's delivery commands to ask for what they need and answer
  So that the published study behind every number is in front of me

  Scenario: The payload says what the format costs, not only what it is
    When I plan an "rnp" payload
    Then it says how long it persists and what it risks integrating

  Scenario: An AAV cargo that does not fit says what to do instead
    When I plan an AAV for "liver" with a 6000 bp cargo
    Then it names a strategy and how many vectors it takes

  Scenario: A dose for a person is refused, in the window
    When I ask the animal dose window for a dose for "human"
    Then the answer is a refusal, and it says no dose is calculated for a person
    And the refusal is the answer itself, not a dialog that can be dismissed

  Scenario: The same refusal holds under every name for a person
    Then "person", "patient" and "homo_sapiens" are refused in the same words

  Scenario: An animal dose is the dose a study of that species used
    When I ask the animal dose window for a 0.02 kg "mouse"
    Then the dose is given for that one animal

  Scenario: Biodistribution reports a study's order, not a number of ours
    When I ask where "AAV8" went in a "mouse"
    Then the tissues are ranked and the study is cited

  Scenario: The regulatory path is a map of the statutes
    When I ask for the regulatory path in "pl"
    Then the answer says it is not legal advice
