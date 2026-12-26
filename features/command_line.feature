# SPDX-License-Identifier: CC-BY-SA-4.0
Feature: Using RbBioLab AI from the command line
  As a researcher who works in a terminal and in scripts
  I want the design steps available as commands
  So that I can run them over many targets and keep the output

  Scenario: Designing guides from a FASTA file
    When I run "guides --fasta examples/HBB_exon1.fa --top 5"
    Then the command succeeds
    And the output has a candidate table with 5 rows
    And the research-use-only statement is printed

  Scenario: Machine-readable output
    When I run "guides --fasta examples/HBB_exon1.fa --top 2 --json"
    Then the command succeeds
    And the output is JSON with 2 candidates

  Scenario: A germline design is refused at the command line
    When I run "safety --gene HBB --context embryo"
    Then the command fails
    And the output says the design is refused

  Scenario: A missing file is reported as an error
    When I run "guides --fasta /nonexistent.fa"
    Then the command fails
    And no backtrace is printed
