# SPDX-License-Identifier: CC-BY-SA-4.0

Feature: The record behind a result
  A rate, a plan and a figure are claims about an experiment, and a claim is
  worth the record behind it. RbBioLab AI keeps that record — which protocol
  version was followed, which lot went in, how many passages the cells had,
  which container the analysis ran in — and says plainly where the record has
  a hole in it.

  Scenario: A protocol edit makes a new version instead of changing the old one
    Given a protocol for RNP electroporation
    When I change the voltage in the protocol
    Then the change is a new version that names the digest it supersedes
    And the first version still has its own digest
    And the diff names the step whose text changed

  Scenario: An experiment records the protocol version it followed
    Given a project with an experiment run under the protocol
    When I revise the protocol afterwards
    Then the report warns that the experiment followed another version

  Scenario: The freezer cannot owe you plasmid
    Given 40 ug of a plasmid in the inventory
    When I try to take out 41 ug
    Then RbBioLab AI refuses and says how much is left

  Scenario: A lot is recorded with the tube it came in
    Given 40 ug of a plasmid in the inventory
    When I restock it from a new lot
    Then the movement names the lot, so a lot-dependent result stays traceable

  Scenario: Passages are counted in doublings, not in splits
    Given cells thawed at passage 8
    When I split them 1:4 and then 1:8
    Then the record says 5.0 population doublings since the thaw
    And the figure says it came from the split ratios

  Scenario: Cells with no authentication on record
    Given cells thawed at passage 8
    Then the record warns that no STR profile and no mycoplasma test are on file

  Scenario: The register names what is incomplete
    Given a project with a construct nothing was done with
    Then the register names the unused construct
    And an open experiment is named as open rather than as an error

  Scenario: A pipeline pins its containers by digest
    When I write an amplicon pipeline with an image pinned by tag
    Then RbBioLab AI refuses, because a tag moves under the record

  Scenario: A written pipeline is not a run
    When I write an amplicon pipeline for Nextflow
    Then the files say that nothing has been executed
    And a tool with no container is listed rather than left out

  Scenario: An audit trail shows a later change
    Given a sealed audit trail of a project
    When an entry in the middle is edited
    Then verification names the entry where the chain breaks

  Scenario: A correction is an entry, never an edit
    Given a sealed audit trail of a project
    When I correct an entry
    Then both the correction and the entry it supersedes stay in the trail

  Scenario: The report says which sections have nothing behind them
    Given a project with an experiment run under the protocol
    When I export the report as PDF
    Then the PDF opens with a PDF header and carries the report's text
    And the sections with nothing behind them say so
