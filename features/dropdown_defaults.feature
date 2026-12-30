# SPDX-License-Identifier: CC-BY-SA-4.0
Feature: A dropdown nobody touched
  As someone filling in a window
  I want the lists to show what they will actually send
  So that the answer is mine and not the first entry of a list

  Scenario: A field I never touched says nothing rather than guessing
    When I open the strategy window without touching the zygosity
    Then the zygosity field says it is not stated
    And the command is given no zygosity at all

  Scenario: A field with a conventional answer shows that answer
    When I open the primer window without touching the purpose
    Then the purpose field holds pcr

  Scenario: The biodistribution window asks how the vector was given
    When I open the biodistribution window
    Then the window asks how the vector was given to the animal
    And it does not offer golden_gate as a way of giving it

  Scenario: The pipeline window asks for a workflow runner
    When I open the pipeline window
    Then the runner field offers nextflow and snakemake
    And it does not offer gromacs

  Scenario: Every optional list in the application declares what it sends
    When I look at every optional list in every window
    Then each one declares the value it will send
    And that value is one of the values it offers
