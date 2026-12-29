# SPDX-License-Identifier: CC-BY-SA-4.0
Feature: Chromatin and the epigenome are read per cell type
  As someone designing an edit in a particular kind of cell
  I want every epigenetic answer to name the cells it is about
  So that an answer from the wrong cell type cannot pass for the right one

  Scenario: A query without a cell type is refused rather than defaulted
    When I ask whether a region is accessible without naming the cells
    Then the answer is refused, and the refusal says why a default would be worse

  Scenario: A track from another biosample is refused, not averaged in
    Given an ATAC-seq track measured in "k562"
    When I ask about the same region in "hspc"
    Then the answer is refused because the two are different epigenomes

  Scenario: An accessible region is reported with the biosample and the assay
    Given an ATAC-seq track measured in "hspc"
    When I ask about a region the track covers in "hspc"
    Then the answer names the biosample, the assay and the share of the region covered

  Scenario: Closed chromatin is named as a reason no sequence score shows
    Given an H3K9me3 track measured in "hspc"
    When I read the chromatin state of a region it covers in "hspc"
    Then the state is constitutive heterochromatin
    And the claim says low efficiency is expected despite a good sequence score

  Scenario: A methylation level is never shown without its coverage
    Given a per-CpG methylation file with read counts, measured in "hepatocyte"
    When I read the methylation of a region it covers in "hepatocyte"
    Then the level is shown with the number of CpGs and the median coverage

  Scenario: A region the assay did not cover is not called unmethylated
    Given a per-CpG methylation file with read counts, measured in "hepatocyte"
    When I read the methylation of a region the file does not cover in "hepatocyte"
    Then the answer says the region was not measured

  Scenario: An imprinting control region is flagged where one is touched
    Given a per-CpG methylation file over an imprinting control region in "hspc"
    When I read the methylation of that region in "hspc"
    Then the answer names the imprinting control region
    And it says the germline refusal still applies

  Scenario: A CTCF site without its motif orientation is refused
    Given a CTCF file whose sites have no strand
    When I read the CTCF sites in "k562"
    Then the answer is refused because a convergent pair is not a divergent pair

  Scenario: A domain boundary between two positions is reported
    Given called contact domains measured in "k562"
    When I relate two positions on either side of a boundary in "k562"
    Then the answer says they are in different domains and what a boundary deletion does

  Scenario: Every claim carries its evidence level
    Given an ATAC-seq track measured in "hspc"
    When I ask about a region the track covers in "hspc"
    Then every claim in the answer carries an evidence level

  Scenario: A link's evidence is the evidence of the method behind it
    Given element-to-gene links from the Activity-by-Contact model in "k562"
    When I list what the element is linked to
    Then the link is marked inferred, and the note says it is a prediction

  Scenario: A methylation clock is reported as the model's output
    When I report the Horvath clock output 47.2
    Then the answer says it is not a biological age
    And it names the population the model was trained on

  Scenario: No motif matrix ships with the application
    When I list the motif collections
    Then each one carries its licence and says the matrices are fetched, not shipped
