# SPDX-License-Identifier: CC-BY-SA-4.0
Feature: What an edit leaves behind, which an efficiency number does not say
  As someone choosing between repair alleles
  I want to know what protein each one makes and what regulation it disturbs
  So that I do not ship a knockout that is really a dominant-negative

  Scenario: A transcript that escapes decay is shown as making a protein
    Given an allele whose stop codon sits in the last exon
    When I ask what the transcript comes to
    Then the answer says the transcript escapes decay
    And the answer says a shortened protein is not the same as no protein
    And the answer says decay here is a rule and not a measurement

  Scenario: A surviving product that can interfere is named as such
    Given a product that keeps its binding domain and has lost its catalytic one
    When I ask what survives
    Then the answer says a dominant-negative is in play
    And the answer says a good knockout score may be the wrong answer here
    And the answer gives no probability of interference

  Scenario: A bystander stop is a reason to reject the design
    Given a base editor window holding a bystander that makes a stop codon
    When I classify the window
    Then the answer says the bystander is a reason to reject the design
    And the answer says an editing window is not an editing rate

  Scenario: An imprinted locus is a hard warning with the allele named
    Given an edit that touches an imprinting control region
    When I ask what the edit disturbs besides the protein
    Then the warning names which parental allele carries the mark
    And the answer asks me to phase the alleles

  Scenario: A cassette's silencing risk comes without a probability
    When I ask what a CAG cassette in a closed region risks
    Then the answer says no probability of silencing can be given
    And the answer says CAG was reported to silence in vivo
    And the answer asks for expression per cell rather than a pool average

  Scenario: The alleles are ranked twice, and the rankings are both shown
    Given a cut site in a coding sequence
    When I rank the repair products by what they leave behind
    Then both the frequency ranking and the consequence ranking are shown
    And the answer says the two rankings disagree
