# SPDX-License-Identifier: CC-BY-SA-4.0
Feature: Reading the data on one ruler
  As someone comparing measurements made at different levels
  I want them drawn on one ruler with what they mean beside them
  So that I read the picture the same way I would read the table

  Scenario: A frame belongs to one biosample
    When I put accessibility from HSPC and a ChromHMM state from K562 on one frame
    Then the browser refuses the frame
    And the refusal says the average would be a picture of neither

  Scenario: A guide drawn over a track is a position
    When I draw a guide candidate over the accessibility track in HSPC
    Then the view says a guide drawn over a track is a position
    And the view says the tracks were not measured in the same cells at the same time

  Scenario: Methylation is read molecule by molecule
    When I map ten reads where half are fully methylated and half are not
    Then the map shows two distinct patterns
    And the map says the mean over them describes no molecule in the mixture

  Scenario: A CpG nobody covered is not a zero
    When I map reads that cover no CpG in the region
    Then the map says that is a coverage result rather than a methylation result

  Scenario: The genes within reach come with what put them there
    When I ask what is within reach of a target inside a domain
    Then the panel lists the gene in that domain
    And the panel says reach is where to start looking rather than the answer

  Scenario: The protein ruler answers the coverage question
    When I draw a protein whose edited region no peptide covers
    Then the view says in its title that the edited region is not covered
    And the view says an uncovered region is unmeasured rather than unchanged

  Scenario: An annotated spectrum is still a mass match
    When I annotate a spectrum against the peptide PEPTIDEK
    Then the ions that did not match are listed beside the ones that did
    And the view says the identification was the search engine's
