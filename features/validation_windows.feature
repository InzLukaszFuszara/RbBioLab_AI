# SPDX-License-Identifier: CC-BY-SA-4.0
Feature: The validation commands have windows
  As a user reading an experiment back
  I want the ribbon's validation commands to answer in the window
  So that no rate reaches me without the data it rests on

  Scenario: An editing rate comes with the reads behind it
    When I analyse an amplicon run of 60 unedited and 40 edited reads
    Then the rate is shown with the number of reads analysed and discarded

  Scenario: A decomposition comes with its fit
    When I decompose a Sanger trace against its control
    Then the fit quality and the upstream aberrance are shown with it

  Scenario: A cleavage estimate says what share of the lane it rests on
    When I quantify a lane of 1000, 300 and 200
    Then the indel estimate is shown with the cleaved share of the lane

  Scenario: A structural report counts the alignments it read
    When I read a table of 3 alignments, one of them split
    Then the share is given against those 3 alignments

  Scenario: An empty table is an empty table, not a clean result
    When I read a table with no alignments in it
    Then it says the table holds no alignments

  Scenario: Only the read file leaves the main loop
    Then the amplicon window runs off the main loop and the others in the window
