# SPDX-License-Identifier: CC-BY-SA-4.0

Feature: What RbBioLab AI writes itself when it may not ship someone else's code
  Some of the software this field runs on cannot be shipped inside a GPL-3
  application: its licence forbids redistribution, or restricts use to
  non-commercial research. Where the method behind it is published, RbBioLab AI
  writes its own and says plainly which parameters are measured and which are
  its own. Where it cannot, it says that instead of pretending.

  Scenario: Secondary structure from the coordinates, without DSSP
    When I assign secondary structure to the example capsid structure
    Then the helices match the ones the depositor recorded in the file
    And it says the assignment is this project's code and not DSSP's
    And it lists what it does not assign

  Scenario: A difference from the file is not called an error
    When I compare my assignment with the file's own records
    Then it says a difference is not an error on either side

  Scenario: A model without a backbone is refused
    When I ask for secondary structure of a structure with no protein backbone
    Then it refuses rather than guessing a fold

  Scenario: Folding an RNA without ViennaRNA
    When I fold the sequence "GGGGAAAACCCC"
    Then the structure is "((((....))))"
    And the energy is below zero

  Scenario: The fold says which of its parameters are measured
    When I fold the sequence "GGGGAAAACCCC"
    Then it says the absolute free energy is not a measurement
    And it says the loop penalties are this project's own

  Scenario: A sequence that cannot pair is left alone
    When I fold the sequence "AAAAAAAAAAAA"
    Then no pair is made and the energy is zero

  Scenario: My own parameter table is used when I have one
    When I fold "GGGGAAAACCCC" with a parameter table of my own
    Then it says the energies come from the table I supplied
