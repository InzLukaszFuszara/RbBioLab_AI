# SPDX-License-Identifier: CC-BY-SA-4.0
Feature: Recording a design in the laboratory notebook
  As a researcher who must be able to show where a result came from
  I want project, construct, experiment, data and conclusion linked
  So that every conclusion can be traced back to the design that produced it

  Scenario: A finished experiment can be traced end to end
    Given a project for gene "HBB" in "hspc"
    When I add the construct "pX458-HBB-g3"
    And I run the experiment "RNP nucleofection" on it
    And I attach the data file "run1.fastq.gz"
    And I conclude "62 % indel, no detectable off-target"
    Then the trace links the construct, the data and the conclusion
    And the trace carries the research-use-only statement
    And the audit trail records every step

  Scenario: A project survives being saved and reopened
    Given a project for gene "HBB" in "hspc"
    When I add the construct "pX458-HBB-g3"
    And I save and reopen the project
    Then the reopened project still has the construct
