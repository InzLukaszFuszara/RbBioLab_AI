# SPDX-License-Identifier: CC-BY-SA-4.0
Feature: Guides are ranked for chromatin as well as for sequence
  As someone whose guide has to work in a particular kind of cell
  I want the chromatin at the target reported beside the sequence score
  So that I can see when the two disagree instead of averaging them away

  Scenario: Ranking for chromatin without naming the cells is refused
    Given an accessibility track and a sequence of candidates
    When I rank the candidates without naming the cells
    Then the designer refuses, and says why a default would be worse

  Scenario: The chromatin term is a column of its own
    Given an accessibility track and a sequence of candidates
    When I rank the candidates in "hspc"
    Then the table has a chromatin column beside the sequence score
    And the cells the chromatin was read in are named

  Scenario: A candidate in closed chromatin is flagged, not dropped
    Given an accessibility track that covers nothing at the target
    When I rank the candidates in "hspc"
    Then every candidate is still in the table
    And each one carries the reason and the alternatives to try

  Scenario: A repressive mark says what to expect, not a percentage
    Given an H3K9me3 domain over the target
    When I rank the candidates in "hspc"
    Then the flag says low efficiency is expected despite a good sequence score
    And no efficiency in percent is given

  Scenario: The cut site is placed against the nucleosome
    Given a nucleosome call over the cut site
    When I rank the candidates in "hspc"
    Then the answer says how far the cut site is from the dyad

  Scenario: Methylation is reported for what it actually affects
    Given a methylated CpG inside the protospacer
    When I rank the candidates in "hspc"
    Then the answer says SpCas9 is not blocked by CpG methylation
    And it names cloning and the methylation-sensitive nucleases instead

  Scenario: The term says what it is
    Given an accessibility track and a sequence of candidates
    When I rank the candidates in "hspc"
    Then the notes say the term is a heuristic and not a predicted efficiency
