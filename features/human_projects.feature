# SPDX-License-Identifier: CC-BY-SA-4.0
Feature: Ten published somatic-therapy projects, run through the window
  As someone designing a somatic edit for an inherited human disease
  I want to run a published project through the application from the first
  window to the last
  So that I can see what the application answers where the trial or the
  laboratory already knows what the answer was

  Every scenario works on the real locus of the paper it names, fetched from
  NCBI by tools/fetch_human_examples.rb and kept under examples/human with its
  provenance. The disease alleles have no deposited sequence of their own and
  are derived there from the public reference by the change the paper reports,
  so no person's genotype is in the repository.

  Every project here is somatic. The germline refusal is untouched by all of
  them, and nothing in this feature calculates a dose for a person.

  # The +58 and +55 erythroid enhancers of BCL11A, the target of the editing
  # approved for sickle cell disease and transfusion-dependent thalassaemia.
  Scenario: Sickle cell disease — disrupting a transcription factor's seat
    Given the window has the BCL11A enhancer open
    When I look for guides at the +58 half E-box/GATA motif
    Then the published enhancer guide is among them
    And its cut falls inside the motif
    When I plan the deletion between the +58 and +55 cuts
    Then the fragment removed is about three kilobases
    And an inversion of the enhancer fragment is named among the outcomes

  Scenario: Sickle cell disease — the off-target scan is a scan of one genome
    Given the window has the BCL11A enhancer open
    When I scan the published enhancer guide against the locus itself
    Then the scan reports what it searched

  # The sickle codon taken to Hb G-Makassar with an adenine editor, rather
  # than cut.
  Scenario: Sickle cell disease — editing the sickle codon to a benign variant
    Given the window has the sickle allele of HBB open
    When I ask which base editors reach the second base of codon 6
    Then an adenine editor on an NRCH protospacer adjacent motif is offered
    And the target base sits at position 7 of the protospacer
    And the edited codon reads alanine
    And the substrates outside the window are named as well

  # A liver-directed knockout given as a lipid nanoparticle.
  Scenario: Transthyretin amyloidosis — a particle for the liver, and no dose
    Given the window has the TTR exon open
    When I look for guides in the exon
    Then guides are found
    When I formulate a lipid nanoparticle carrying the editor's messenger RNA
    Then the particle is reported with the lipids and the ratio
    And the answer says the particle reaches hepatocytes through apolipoprotein E
    When I ask for a systemic dose for a person
    Then the application refuses

  # c.2991+1655A>G in CEP290 intron 26, and the pair of cuts that removes it.
  Scenario: Leber congenital amaurosis 10 — a splice site that should not exist
    Given the window has the CEP290 intron open
    When I compare the intron with the allele that carries c.2991+1655A>G
    Then one splice donor is gained and none is lost
    And the answer says a site gained is not an exon included
    When I look for guides either side of the variant with a nuclease that fits one capsid
    Then there are guides on both sides

  # Skipping exon 51, the exon that returns the frame to the commonest
  # Duchenne deletions.
  Scenario: Duchenne muscular dystrophy — putting the reading frame back
    When I work out the frame for a deletion of exons 48 to 50
    Then the frame is shifted
    When I take exon 51 out as well
    Then the frame reads through
    And the junction between exon 47 and exon 52 is named
    And the answer says the frame reading through is not a working protein

  # The Padua variant, written into the factor IX gene rather than added on a
  # vector.
  Scenario: Haemophilia B — writing one codon of the Padua variant
    Given the window has the F9 exon open
    When I design a donor that writes the Padua codon
    Then the donor carries the changed codon
    And the Padua donor is offered as a single-stranded oligo

  # F508del put back by prime editing, with no double-strand break.
  Scenario: Cystic fibrosis — putting the lost codon back without a break
    Given the window has the F508del allele of CFTR open
    When I design a pegRNA that writes the three bases back
    Then the primer binding site is of the published length
    And a second nick that only cuts after the edit is offered

  # A protospacer adjacent motif that one allele has and the other has not.
  Scenario: Huntington disease — editing one allele and not the other
    Given the window has the HTT promoter open
    When I list the guides on this allele
    And I list the guides on the allele carrying the other base of rs2857935
    Then one guide is on the first allele only
    And that guide's cut is at the variant

  # Silencing rather than cutting: a repressor at the promoter's CpG island.
  Scenario: Familial hypercholesterolaemia — silencing PCSK9 without a break
    Given the window has the PCSK9 promoter open
    When I look for CpG islands in it
    Then one island covers the transcription start site
    When I design a repressor at that start site for hepatocytes
    Then guides are offered with their distance from the start site
    And the answer says no double-strand break is not no risk

  # A corrective cassette, where the gene is added rather than edited.
  Scenario: X-linked severe combined immunodeficiency — the cassette to carry
    Given the coding sequence of the common gamma chain is open
    When I check whether it fits one adeno-associated virus capsid
    Then it fits a single vector
    When I review the coding sequence for what a vector would do to it
    Then the review names the splice motifs it found
    And the review says a motif match is a place to look
