# SPDX-License-Identifier: CC-BY-SA-4.0
Feature: Choosing a target and an editing strategy
  As a scientist starting a genome-editing project
  I want the mechanism of the disease classified before any guide is designed
  So that the edit I plan treats what the variant actually does

  Scenario: A correctable recessive loss of function in stem cells
    When I plan a strategy for "HBB" with a "missense" variant inherited as "recessive" in "hspc" cells
    Then the mechanism is "loss_of_function"
    And the recommended strategy is "Point correction"
    And the plan says a somatic edit is sufficient
    And every strategy names the version that designs it

  Scenario: A toxic dominant allele in post-mitotic neurons
    When I plan a strategy for "HTT" with a "repeat_expansion" variant inherited as "dominant" in "cns_neuron" cells
    Then the mechanism is "gain_of_function"
    And the recommended strategy is "Transcriptional silencing"
    And no strategy offers homology-directed repair
    And the plan leaves somatic sufficiency as an open question

  Scenario: An uncertain mechanism is reported instead of guessed
    When I plan a strategy for "SOD1" with a "missense" variant inherited as "dominant" in "cns_neuron" cells
    Then the mechanism is "uncertain"
    And the plan asks for a functional assay before an editing strategy is chosen
    And every strategy is marked as one of two incompatible bets

  Scenario: A germline target is refused before any strategy is produced
    When I plan a strategy for "HBB" with a "missense" variant inherited as "recessive" in "embryo" cells
    Then the plan is refused as germline editing

  Scenario: The wizard walks the decisions in order
    Then the wizard's first three steps are "Target, Mechanism, Strategy"
    And the wizard steps of later versions are listed but not available

  Scenario: The strategy command explains its recommendation
    When I run "strategy --gene HBB --consequence missense --inheritance recessive --cell-type hspc"
    Then the command succeeds
    And the output names the mechanism, the target cells and the recommended strategy
    And the research-use-only statement is printed
