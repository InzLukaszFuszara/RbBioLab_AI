# SPDX-License-Identifier: CC-BY-SA-4.0
Feature: The window opens files, and asks for what a command needs
  As a user who works in the window
  I want to open a file and have every command find it
  So that I do not have to name the same file to each command in turn

  Scenario: What is open is named once and found by every command
    Given the window has nothing open
    When I open the FASTA file "examples/HBB_exon1.fa"
    Then the window says it holds a 300 bp sequence
    And a command asking for a target sequence is given that file by the key the command line uses

  Scenario: A file the reader refuses is refused in the reader's own words
    When I open a FASTA file that is not there
    Then the window says the file is not there, and nothing is opened

  Scenario: A project is written and read back
    Given a project named "Sickle cell"
    When I save it and open it again
    Then the project that comes back is named "Sickle cell"

  Scenario: Saving nothing is refused rather than writing an empty file
    Given the window has nothing open
    When I save the project
    Then it refuses, because there is no project open

  Scenario: A form asks for exactly what the command line takes
    Given the form for "guides" asking for a FASTA file, a nuclease and how many to report
    Then its nuclease field offers the nucleases the domain layer knows
    And its nuclease field starts at the default the command line uses
    When I type "10" into the field for how many to report
    Then the command would be given the whole number 10

  Scenario: A form says what is missing instead of inventing it
    Given the form for "guides" asking for a FASTA file, a nuclease and how many to report
    Then it says a FASTA file is still needed
    When I give it the FASTA file "examples/HBB_exon1.fa"
    Then it is ready to run

  Scenario: A long command can really be cancelled
    Given a command that reads a hundred records and looks at its token
    When I cancel it after the first few
    Then it stops before the hundredth record
    And the window says it was cancelled
