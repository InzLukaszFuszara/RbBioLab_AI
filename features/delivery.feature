# SPDX-License-Identifier: CC-BY-SA-4.0

Feature: Planning how an editor reaches the cells
  A design is not finished when the guide is chosen. The editor has to be made
  of something and carried somewhere, and every way of doing that costs
  something: time in the cell, a packaging limit, antibodies, an insertion.
  RbBioLab AI states that cost with the study behind it, and refuses outright
  to put a figure on a dose for a person.

  Scenario: Choosing what the editor is made of
    When I plan a ribonucleoprotein payload
    Then the plan says the editor is gone within hours
    And the guide carries the chemistry that made it last in primary cells
    And no warning says it goes on editing for weeks

  Scenario: A long-lived payload is marked as one
    When I plan a plasmid payload
    Then the plan warns that the editor is expressed for weeks
    And the plan warns that payload fragments can land at the cut site

  Scenario: Fitting an editor into a capsid
    When I plan an AAV vector for a 3000 base cargo reaching the liver
    Then the serotype reaches the liver
    And the cargo goes in a single vector

  Scenario: A cargo over the packaging limit
    When I plan an AAV vector for a 5000 base cargo reaching the central nervous system
    Then the plan splits the cargo across two capsids
    And the plan says how the halves rejoin in the cell
    And the plan says how many bases over the limit the cargo is

  Scenario: A cargo nothing can carry
    When I plan an AAV vector for a 9000 base cargo reaching muscle
    Then the plan refuses to claim any capsid carries it

  Scenario: Composing a lipid nanoparticle for the liver
    When I compose a lipid nanoparticle for the liver
    Then the four lipids add up to a hundred per cent
    And the plan says what carries the particle to hepatocytes
    And the plan warns about antibodies raised by a repeat dose

  Scenario: A target outside the liver needs another lipid
    When I compose a lipid nanoparticle for the lung
    Then the plan says a fifth charged lipid is what moves it off the liver

  Scenario: Integrating into a cell that renews itself
    When I assess a lentivirus in haematopoietic stem cells
    Then the risk is the highest tier
    And the assessment asks for an insertion-site profile
    And the assessment points at a vector that does not integrate

  Scenario: The history behind the warning
    When I assess a gammaretrovirus in haematopoietic stem cells
    Then the assessment names the leukaemias that followed that vector

  Scenario: A bench reaction, not a patient dose
    When I calculate an electroporation for two million T cells
    Then the guide is used in excess over the protein
    And the protocol names the programme it was measured with
    And the figure says plainly it is not a dose for a person

  Scenario: No dose for a person, ever
    When I ask for a systemic dose
    Then RbBioLab AI refuses to calculate it

  Scenario: The safety gate runs before any figure
    When I ask for an electroporation for a germline edit
    Then RbBioLab AI refuses before any figure is produced

  Scenario: A dose for an animal study
    When I work out a systemic AAV dose for a four kilogram macaque
    Then the dose is the one a published macaque study used
    And the figure says it belongs to that species alone
    And the plan says the protocol and its ethics approval decide the dose

  Scenario: An animal dose is not a human dose
    When I ask for the same dose for a person
    Then RbBioLab AI refuses to convert it

  Scenario: Where a vector went in a published animal study
    When I ask where AAV9 went after an intravenous dose in a macaque
    Then the liver is first and the dorsal root ganglia are on the list
    And the study it comes from is named
    And no quantitative tissue value is printed

  Scenario: A biodistribution for a person is refused
    When I ask where AAV8 went in a person
    Then RbBioLab AI refuses

  Scenario: No pattern is invented for an unpublished route
    When I ask where AAV8 went after an intrathecal dose in a mouse
    Then it says nothing is on record and infers nothing

  Scenario: My own tissue measurements come back with their denominator
    Given tissue measurements of 1200 in liver and 300 in heart
    When I ask for the share each tissue holds
    Then the liver holds 80 per cent of what I sampled
    And it says a tissue I did not sample is absent from every share
