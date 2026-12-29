# SPDX-License-Identifier: CC-BY-SA-4.0
Feature: The editor is a construct I design, not a black box I name
  As someone building a fusion protein around a Cas enzyme
  I want the layout, the cargo budget and the split point laid out honestly
  So that I find out before ordering that the construct cannot be delivered

  Scenario: No protein sequence ships with the application
    When I list the domains an editor is built from
    Then each domain carries its length, its source and its licence
    And no amino-acid sequence is shown
    And the answer says the sequence comes from my own file

  Scenario: A fusion says what the arrangement means
    When I lay out a dCas9 fused to KRAB
    Then the layout places a localisation signal at both termini
    And the answer says that domain order changes activity
    And the answer says this is a layout and not an assembled construct

  Scenario: A construct too large for an AAV is told so before it is ordered
    When I lay out a SpCas9 fused to VPR against an AAV
    Then the answer says it does not fit
    And the answer says what the promoter and the polyA take out of the budget

  Scenario: A split point inside a functional domain is a warning
    When I split SpCas9 at residue 820
    Then the answer says the split falls inside the HNH domain
    And the answer says a split through a domain can give a protein that does not work

  Scenario: A published split point is trusted over the boundary table
    When I split SpCas9 at residue 574
    Then the answer names the published split
    And the answer says reconstitution is measured and not predicted

  Scenario: An editor being off is a measurement, not a setting
    When I ask how to turn the editor off with a degron
    Then the answer asks me to show the protein is gone
    And the answer says a ligand withdrawn is not a protein degraded

  Scenario: The sequence supports arithmetic, not a folding prediction
    Given a fusion sequence I wrote myself
    When I ask what the sequence says about solubility
    Then the answer gives an isoelectric point and a net charge
    And the answer says no folding free energy is calculated

  Scenario: A splice motif in the coding sequence is a place to look
    Given a coding sequence with a donor consensus in it
    When I review the coding sequence
    Then the answer says a motif match is not a splice site
    And the answer says whether the protein survived the rewrite
