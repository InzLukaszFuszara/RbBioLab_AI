# SPDX-License-Identifier: CC-BY-SA-4.0
Feature: The construct studio has windows
  As a user building a construct in the window
  I want the ribbon's construct commands to ask for what they need and answer
  So that the donor, the map, the reaction and the order sheet are one piece of work

  Background:
    Given the studio has the example sequence open

  Scenario: The donor carries the arms and the changes that stop a re-cut
    When I design a donor that writes "A" at position 120
    Then the template is shown with the length of each homology arm
    And every blocking change says why it is there

  Scenario: The map says which shape it is drawn as
    When I map the open construct
    Then what is on the map is listed
    And it says the ring is drawn as a line until the instanced pipeline lands

  Scenario: A digest reports the ends, not only the lengths
    When I digest the construct with "EcoRI"
    Then every fragment is reported with the end it is left with

  Scenario: A cassette is a layout with its sources, because no part ships here
    When I build a selection cassette with the "PuroR" marker
    Then the layout and its length are shown
    And each part says where its bases come from and under which licence

  Scenario: An export writes a file and says nothing left the machine
    When I export the construct from the window as GenBank
    Then the file is written where I asked
    And the answer says nothing was sent anywhere

  Scenario: Nothing in the studio leaves the main loop
    Then every construct window runs in the window itself
