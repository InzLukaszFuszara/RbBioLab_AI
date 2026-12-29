# SPDX-License-Identifier: CC-BY-SA-4.0
Feature: The safety, law and programme commands have windows
  As a user whose work has to stand up to a committee
  I want these windows to say what the record supports and no more
  So that nothing in the application reads as an opinion it cannot give

  Scenario: A germline design is refused in the window
    When I put a "zygote" design through the gate
    Then the answer is a refusal
    And no field in any of these windows could turn that refusal off

  Scenario: A somatic design passes, so the gate is a judgement
    When I put an "hspc" design through the gate
    Then the gate answers without refusing

  Scenario: The GMO answer is not read as the whole duty
    When I classify an "aav" delivery
    Then it says the clinical-trial regime applies in addition

  Scenario: Consent is checked element by element
    When I review a consent record with only a purpose in it
    Then every element is listed, and the missing ones say why

  Scenario: Silence at a gate is not a pass
    When I judge the "safety_studies" milestone with nothing recorded
    Then the outcome is insufficient evidence

  Scenario: A model is listed with what it cannot answer
    When I list the animal models
    Then each one carries what it cannot answer

  Scenario: An estimate shows no cost it was not quoted
    When I estimate the programme
    Then it answers in a range of months
    And it says no unquoted cost is shown
