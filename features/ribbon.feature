# SPDX-License-Identifier: CC-BY-SA-4.0
Feature: The ribbon is the application's menu
  As a user moving through a wide workflow
  I want the commands in a ribbon rather than in nested menus
  So that the commands of the step I am on are in front of me

  Scenario: The ribbon covers the whole workflow
    Then the ribbon has the tabs "Home, Reference data, Design, Construct, Delivery, Validation, Model, Notebook, Safety, Programme"
    And every ribbon tab has at least one group of commands
    And every ribbon command names an action

  Scenario: Every command the ribbon shows is live in this version
    Then no ribbon command is disabled
    And the command "Export report" is enabled
    And the command "Register" is enabled
    And the command "Audit trail" is enabled
    And the command "Find guides" is enabled
    And the command "AAV" is enabled
    And the command "Electroporation" is enabled
    And the command "Amplicon NGS" is enabled
    And the command "Duplex energy" is enabled
    And the command "Prime editing" is enabled
    And the command "Plasmid editor" is enabled
    And the command "Donor" is enabled
    And the command "Milestones" is enabled
    And the command "Dossier" is enabled
