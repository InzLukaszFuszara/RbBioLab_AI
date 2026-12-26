# SPDX-License-Identifier: CC-BY-SA-4.0
Feature: Designing guide RNAs for a target sequence
  As a researcher planning a genome-editing experiment
  I want ranked guide candidates for my target
  So that I can pick the ones most likely to cut where I intend

  Background:
    Given the example target sequence "HBB_exon1.fa"

  Scenario: Candidates are found on both strands
    When I design guides with SpCas9
    Then I get candidates on both strands
    And every candidate sits next to a valid PAM
    And every candidate is 20 bases long

  Scenario: Candidates are ranked best first
    When I design the 10 best guides with SpCas9
    Then I get 10 candidates
    And they are ordered from best to worst

  Scenario: A different nuclease changes the candidates
    When I design guides with Cas12a
    Then every candidate is 23 bases long
    And every candidate sits next to a valid PAM

  Scenario: Off-targets are reported with their mismatches
    When I design the 3 best guides with SpCas9 scanning the target for off-targets
    Then each candidate reports a specificity between 0 and 1
    And no reported off-target is the candidate's own site

  Scenario: The target is too short to design against
    Given the target sequence "ACGTACGT"
    When I try to design guides with SpCas9
    Then I am told the sequence is too short
