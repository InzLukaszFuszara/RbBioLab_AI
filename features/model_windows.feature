# SPDX-License-Identifier: CC-BY-SA-4.0
Feature: The modelling commands have windows
  As a user looking at a structure or a fold
  I want the ribbon's model commands to answer in the window
  So that what was computed and what was only prepared stay apart

  Scenario: A structure read once is a structure the next window can use
    When I read the example structure
    Then the chains, residues and atoms are shown
    And the next window works on the same model without reading it again

  Scenario: An assignment says how far it agrees with the depositor
    When I assign the secondary structure of the example structure
    Then the agreement with the recorded helices and strands is shown

  Scenario: A fold does not pass its energy off as a measurement
    When I fold "GGGAAACCCUUUGGGAAACCC"
    Then the dot-bracket line is as long as the sequence
    And it says the absolute energy is not a measurement

  Scenario: A duplex says which table it was computed on
    When I compute the duplex energy of "GTAACGGCAGACTTCTCCTC"
    Then it names the RNA:DNA parameters and warns off the DNA:DNA ones

  Scenario: The dynamics window simulates nothing and says so
    When I prepare a GROMACS run from the example structure
    Then the window writes the input files
    And the answer says nothing was simulated

  Scenario: A time course for a person is refused
    When I ask kinetics for "human"
    Then the answer is a refusal
