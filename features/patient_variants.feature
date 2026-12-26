# SPDX-License-Identifier: CC-BY-SA-4.0
Feature: Checking guide candidates against the patient's own genome
  As a researcher designing an edit for one patient
  I want candidates checked against that patient's variants
  So that I do not order a guide that cannot bind their genome

  Background:
    Given the example target sequence "HBB_exon1.fa"
    And the patient variant file "patient_HBB.vcf" on chromosome "11"

  Scenario: A variant in the PAM or the seed region invalidates a candidate
    When I design guides with SpCas9 and apply the patient's variants
    Then some candidates are reported as invalidated
    And every invalidated candidate says why it was rejected
    And invalidated candidates are still listed, not dropped

  Scenario: Usable candidates come first
    When I design guides with SpCas9 and apply the patient's variants
    Then the first candidate is usable for this patient

  Scenario: The reference-only design does not know about the patient
    When I design guides with SpCas9
    Then no candidate carries a patient status

  Scenario: The command line shows the patient status
    When I run "guides --fasta examples/HBB_exon1.fa --variants examples/patient_HBB.vcf --chromosome 11 --top 5"
    Then the command succeeds
    And the output has a patient column
