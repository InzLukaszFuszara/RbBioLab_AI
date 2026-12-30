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

  Scenario: The ensemble of structures, without ViennaRNA
    When I ask for the ensemble of "GGGAAACCCUUUGGGAAACCC"
    Then the centroid is the structure the best fold also finds
    And the ensemble free energy is at or below the best fold's
    And it says how much of the ensemble takes the best structure

  Scenario: A guide scaffold the single best structure does not describe
    When I ask for the ensemble of the guide scaffold
    Then it says the ensemble spreads over many structures
    And every base is paired in at most all of the ensemble

  Scenario: Accessibility is the work of holding a window open
    When I ask what it costs to open bases 1 to 3 of "GGGAAACCCUUUGGGAAACCC"
    Then the cost is above zero
    And it says a strand binding there pays for opening it first
    And it says an opening energy is not a binding affinity

  Scenario: A window nothing can pair with is already open
    When I ask what it costs to open bases 3 to 6 of "AAAAAAAAAAAAAAA"
    Then the cost is zero
    And it says the window is open by construction rather than by preference

  Scenario: Modified bases read from the tags, without modkit
    When I read the example alignment's modification tags
    Then each call carries the position it aligned to and what the caller thought
    And a base between the thresholds is reported as no call
    And it says the call is the basecaller's rather than this application's

  Scenario: A reverse-strand read is counted on the strand it was read from
    When I read a reverse-strand alignment whose first cytosine is modified
    Then the call lands on the reference position that base aligns to
    And the call says it was made on the minus strand

  Scenario: A read whose bases were cut off is refused
    When I read an alignment of a hard-clipped read
    Then it refuses rather than counting through the bases that are gone

  Scenario: The calls can be drawn as a methylation map
    When I read the example alignment's modification tags
    Then the reads can be handed to the methylation map as patterns
