# SPDX-License-Identifier: CC-BY-SA-4.0
Feature: Designing with base editors, prime editing and dCas9 effectors
  As a scientist who has chosen a strategy
  I want the editor that carries it out designed against my sequence
  So that I order a construct that can make the change I planned

  Scenario: A base editor is offered only where its window reaches the base
    When I plan base edits for the example locus at position 62 changing "A" to "G"
    Then every plan puts position 62 inside the editor's window
    And every plan lists the other editable bases in that window

  Scenario: A change no base editor can make is reported, not approximated
    When I plan base edits for the example locus at position 62 changing "A" to "T"
    Then no base editor is offered
    And the command line sends me to prime editing instead

  Scenario: A pegRNA writes exactly the edit that was asked for
    When I design pegRNAs that change position 70 of the example locus to "T"
    Then the reverse transcriptase template spells the edited sequence after the nick
    And the primer binding site anneals to the bases before the nick
    And a nicking guide is offered with its distance

  Scenario: Repair outcomes say how likely a frameshift is
    When I predict the repair outcomes at cut site 41 of the example locus
    Then the predicted products are ranked by frequency
    And the frameshift probability is between 0 and 1
    And the prediction says it is a heuristic to be confirmed by sequencing

  Scenario: An effector is placed by its distance from the TSS
    When I place "KRAB" guides against a TSS at position 150 of the example locus
    Then every guide lands inside the effector's window
    And the plan tells me to tile several guides

  Scenario: A large insertion is a two-step protocol with its own risks
    When I plan a 4000 bp insertion at position 60 of the example locus
    Then the protocol writes a landing site before it inserts the cargo
    And the plan reports any place the cassette could land instead

  Scenario: A scoring model can be plugged in
    Then the built-in scoring models are listed with their versions
    And a registered model is used when it is named

  Scenario: A site that needs a bulge is found only when bulges are allowed
    When I scan a locus carrying a site with one extra base
    Then a mismatch-only scan finds nothing there
    And a scan allowing one looped-out base finds it and says which kind of bulge it needs
    And the bulged site scores below the same site without the bulge

  Scenario: A genome is scanned record by record
    When I scan a two-record genome for the guide
    Then each hit says which record it came from and where in that record
    And the same site is not reported twice
