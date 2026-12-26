# SPDX-License-Identifier: CC-BY-SA-4.0

Feature: Reading the bench result back into the project
  An editing percentage is a measurement, not a design output. RbBioLab AI
  reports every rate with the reads behind it, says which assay could not have
  seen a thing, and refuses to turn a failed fit or a mosaic pool into a
  number that looks settled.

  Scenario: An editing rate from amplicon sequencing
    Given an amplicon sequenced after an edit
    When I analyse the reads against the amplicon
    Then the rate comes with the number of reads it was measured on
    And only changes near the cut site are counted as editing
    And the indel spectrum says how many reads carried each length change

  Scenario: Telling repair from a donor apart from end joining
    Given an amplicon sequenced after an edit with a donor
    When I analyse the reads with the donor
    Then the reads matching the donor are counted as homology-directed repair
    And the rest of the edited reads are counted as end joining

  Scenario: A run too small to carry a rate
    Given forty reads of an edited amplicon
    When I analyse the reads against the amplicon
    Then the report says this is a pilot and not a rate

  Scenario: Indel fractions from a pair of Sanger traces
    Given a control trace and a trace of an edited pool
    When I decompose the edited trace against the control
    Then the decomposition recovers the indel size and its fraction
    And the fit quality is reported beside the fractions

  Scenario: Traces that do not match
    Given a control trace and an edited trace that differ before the cut
    When I decompose the edited trace against the control
    Then RbBioLab AI says no fraction downstream means anything

  Scenario: A gel assay reports what it cannot see
    When I quantify a T7E1 gel with both cleavage products
    Then the indel fraction follows from the reannealing model
    And the result says the assay cannot see an indel shared by every allele

  Scenario: Measured off-target sites against predicted ones
    Given a GUIDE-seq table with an on-target site and two others
    When I compare the measured sites against my predictions
    Then the sites no prediction named are listed separately
    And the assay's own blind spot is stated

  Scenario: The events an amplicon cannot show
    Given alignments carrying a long deletion and a translocation
    When I look for structural events around the cut site
    Then the long deletion is found
    And the report says an amplicon rate on this sample is an underestimate

  Scenario: A cut that p53 did not answer
    Given expression of the p53 targets after an edit, with no response
    When I assess the p53 response
    Then RbBioLab AI says to sequence TP53 before expanding the pool

  Scenario: A phenotype measured on a mosaic pool
    Given a pool with three genotypes
    When I assess the mosaicism
    Then RbBioLab AI says the phenotype belongs to the mixture

  Scenario: A functional readout with too few replicates
    When I summarise a readout with two replicates per group
    Then no p-value is reported and the effect size is given instead
