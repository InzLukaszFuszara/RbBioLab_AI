# SPDX-License-Identifier: CC-BY-SA-4.0
Feature: Proteome data comes with its terms, before it is fetched
  As someone about to download a proteomics database
  I want to be told its licence before I fetch it, not after
  So that I do not build a report out of data I may not pass on

  Scenario: The sources for a kind of data are listed with their terms
    When I ask which sources provide modification sites
    Then each source is listed with its licence
    And the restricted ones are named as restricted
    And the answer says no dataset ships with the application

  Scenario: A protein's features are read from my own UniProt download
    Given a UniProt entry I downloaded
    When I look at what the protein is made of
    Then the domains, modifications and variants are listed
    And the answer warns that an edit lands in one isoform and not another

  Scenario: An abundance carries the tissue it was measured in
    Given a PaxDb abundance file measured in "liver"
    When I read the abundances
    Then every reading names the tissue
    And the answer gives no copies per cell

  Scenario: A protein missing from the file is not reported as absent
    Given a PaxDb abundance file measured in "liver"
    When I ask about a protein the file does not hold
    Then the answer says it was not measured rather than that it is absent

  Scenario: An association is not shown as a measured interaction
    Given a STRING links file with one text-mining edge and one experimental edge
    When I list the partners
    Then the text-mining edge is marked as inferred
    And the answer says a score is not a measurement of binding
