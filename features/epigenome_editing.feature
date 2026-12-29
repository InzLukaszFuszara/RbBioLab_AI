# SPDX-License-Identifier: CC-BY-SA-4.0
Feature: A gene can be repressed or activated without being cut
  As someone who wants to change how much of a gene is made
  I want the designer to place an effector where it has been shown to work
  So that I do not read a good guide score as a reason to expect an effect

  Scenario: Placement, not guide quality, decides what is offered
    Given a promoter sequence with one annotated start site in "k562"
    When I design a repressor against that start site
    Then every guide offered lands inside the effector's window
    And the answer says that tiling several guides is how this is done

  Scenario: The sequence score stays visible beside the placement
    Given a promoter sequence with one annotated start site in "k562"
    When I design a repressor against that start site
    Then each candidate shows its own sequence score as well as its distance

  Scenario: No fold-change is promised anywhere
    Given a promoter sequence with one annotated start site in "k562"
    When I design an activator against that start site
    Then nothing in the answer predicts how far expression will move
    And the answer says the question for an activator is how much, not whether

  Scenario: No double-strand break is not read as no risk
    Given a promoter sequence with one annotated start site in "k562"
    When I design a repressor against that start site
    Then the answer says this is a different risk profile, not the absence of risk

  Scenario: A gene with several start sites is handed back, not resolved
    Given a promoter sequence with two annotated start sites in "k562"
    When I design a repressor against that gene
    Then the design is refused and the refusal names both start sites
    And the refusal says a single position would be a guess

  Scenario: A germline context is refused for an epigenome edit too
    Given a promoter sequence with one annotated start site in "zygote"
    When I design a repressor against that start site
    Then the design is refused as germline editing

  Scenario: An activator is offered at an enhancer only if it was shown to work there
    Given a promoter sequence with one annotated start site in "k562"
    When I aim an activator at an enhancer
    Then the design is refused and names the activator shown to work from enhancers
    When I aim p300 at the same enhancer
    Then guides are offered inside the element

  Scenario: Every effector in the catalogue says what it was shown to do
    When I list the effector catalogue
    Then each entry names the system it was shown in and carries an evidence level
