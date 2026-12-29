# SPDX-License-Identifier: CC-BY-SA-4.0
Feature: The window reaches everything the command line reaches
  As someone who works in the window rather than the terminal
  I want every command to have a window and a way in from the keyboard
  So that nothing is reachable only by typing a command

  Scenario: No button answers with an apology
    When I press every command of the ribbon
    Then every one of them carries out its work or asks for what it needs
    And none of them tells me to use the command line instead

  Scenario: Every command of the command line has a window
    Then each command the CLI understands is carried out by one window
    And only "gui" and "help" belong to the front end itself

  Scenario: The keyboard reaches a command by the name the CLI uses
    When I search the commands for "offtargets"
    Then the off-target scanner is offered

  Scenario: A window that asks for nothing answers at once
    When I press the command "Capabilities"
    Then it answers without asking me for anything
