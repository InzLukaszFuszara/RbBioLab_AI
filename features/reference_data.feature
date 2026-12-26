# SPDX-License-Identifier: CC-BY-SA-4.0
Feature: Working offline with cached reference data
  As a researcher whose laboratory network is restricted
  I want reference data cached locally with its licence recorded
  So that I can work without the network and still credit the sources

  Scenario: A fetched record is cached and served from disk
    Given an empty reference-data cache
    When I fetch the gene "ENSG00000244734" from Ensembl twice
    Then the service was called once
    And the cache records the Ensembl attribution

  Scenario: An offline run uses the cache
    Given an empty reference-data cache
    And the gene "ENSG00000244734" has been fetched from Ensembl
    When I go offline
    Then fetching the same gene still works
    And fetching an uncached gene tells me what is missing

  Scenario: Restricted data is marked
    Then the source "omim" is marked as restricted
    And its attribution warns about the restriction

  Scenario: Chromosome names are resolved against the assembly
    Then "chr11", "11" and "NC_000011" all mean chromosome "11" in GRCh38
    And "chr99" is refused as unknown
