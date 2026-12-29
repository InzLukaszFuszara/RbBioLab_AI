# SPDX-License-Identifier: CC-BY-SA-4.0

Feature: Modelling what a design is made of
  A structure can be read and measured, a duplex energy computed and a sampling
  schedule sketched. None of that is a simulation, and RbBioLab AI says which
  is which: it writes the input a molecular-dynamics engine needs rather than
  pretending to run one, and it puts no curve against a person.

  Scenario: Reading a structure
    Given a structure with a protein chain and a DNA chain
    When I read the structure
    Then the chains are sorted into protein and nucleic acid
    And the secondary structure comes from the file rather than being computed

  Scenario: A predicted model carries its confidence
    Given a predicted model with per-residue confidence
    When I read the structure
    Then each residue reports the confidence the prediction gave it

  Scenario: Reading a Cas9 complex
    Given a structure of a protein, a guide and two DNA strands
    When I assemble the complex
    Then the guide chain and both DNA strands are identified
    And the residues that read the PAM are named
    And the interface between the protein and the nucleic acid is measured

  Scenario: Threading a different guide onto a solved structure
    Given a structure of a protein, a guide and two DNA strands
    When I assemble the complex with a different spacer
    Then RbBioLab AI says the coordinates are unchanged and the letters are not

  Scenario: The guide's own energetics
    When I compute the duplex energy of a spacer
    Then the heteroduplex table is used and not the DNA one

  Scenario: A guide that folds on itself
    When I fold a guide that pairs with itself
    Then the hairpin is reported with its stability
    And RbBioLab AI says it is one hairpin and not an ensemble energy

  Scenario: Handing a structure to a simulation engine
    Given a structure with a protein chain and a DNA chain
    When I prepare a molecular-dynamics run
    Then the input files are written
    And RbBioLab AI states plainly that nothing was simulated
    And the remaining preparation steps are listed

  Scenario: When to sample an animal study
    When I sketch the kinetics of an AAV8 vector in a macaque
    Then the vector clears at the half-life the studies measured
    And expression rises to a plateau
    And the sketch says it is not a pharmacokinetic model

  Scenario: No curve for a person
    When I ask for the kinetics in a person
    Then RbBioLab AI refuses

  Scenario: Drawing a structure
    Given a structure with a protein chain and a DNA chain
    When I draw the structure
    Then a PNG of the requested size comes back
    And the legend says what each colour means
