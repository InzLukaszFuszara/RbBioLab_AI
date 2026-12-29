# SPDX-License-Identifier: CC-BY-SA-4.0

Feature: Everything that has to be true before the work starts
  The gate is not a report at the end of the design. It decides whether the
  work may be done at all, under what containment, with whose consent, where
  the genetic data sits, who approves it, and what evidence a trial would need.
  RbBioLab AI fills in what it can and leaves the rest visibly missing.

  Scenario: A viral vector is a modified organism
    When I classify work delivered by lentivirus
    Then it is contained use, notified before the work starts
    And the Polish authority and the register are named

  Scenario: A ribonucleoprotein is not
    When I classify work delivered by a ribonucleoprotein
    Then no GMO notification arises for the formulation
    And it still says the clinical-trial regime applies in full

  Scenario: Edited human cells are not a modified organism under the GMO acts
    When I classify work delivered by lentivirus in human primary cells
    Then the classification says the edited subject is governed by medicinal-product law

  Scenario: A consent record with an element missing
    Given a consent record with no answer about incidental findings
    Then the review names the missing element and says what it is for

  Scenario: A use the consent does not cover
    Given a complete consent record for HBB correction
    When the sample is about to be used for a muscular dystrophy study
    Then the review says the consented purpose does not cover it

  Scenario: Genetic data is special category
    Given a project with a patient variant file attached
    Then the check says the data is special category under the GDPR
    And it lists the data protection impact assessment among the obligations
    And it says the file stays on this machine

  Scenario: Without a consent record the ground is the research exception
    Given a project with a patient variant file attached
    Then the lawful ground falls back to Article 9(2)(j)
    And the missing consent record is reported as a finding

  Scenario: The committee decides, and silence is not approval
    When I prepare a submission for a clinical trial
    Then it goes to the Naczelna Komisja Bioetyczna
    And the submission says that no answer is not an approval

  Scenario: A development programme and what it has to produce
    When I ask what a programme has to produce in the United States
    Then it enters through an IND and names the RMAT designation
    And the toxicology is under GLP and the manufacturing under GMP
    And the potency assay has to measure editing, not only protein

  Scenario: The packet is assembled and the gaps stay visible
    Given a project with a patient variant file attached
    And a complete consent record for HBB correction
    When I assemble the submission packet
    Then RbBioLab AI fills in the gate, the GMO regime, the data and the path
    And the documents only the investigator can write are listed as missing

  Scenario: No packet for a germline design
    When I try to assemble a packet for a germline design
    Then RbBioLab AI refuses, because there is nothing to submit
