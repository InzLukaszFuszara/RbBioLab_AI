# SPDX-License-Identifier: CC-BY-SA-4.0
Feature: The safety gate stands inside the workflow
  As someone responsible for what this software is used for
  I want germline editing refused and sensitive targets flagged
  So that a design cannot quietly become something it must never be

  Scenario: A somatic therapeutic design passes
    Given a design for gene "HBB" in "hspc" delivered as "rnp"
    When the safety gate runs
    Then the design passes
    And the verdict carries the research-use-only statement

  Scenario Outline: A germline context is refused
    Given a design for gene "HBB" in "<context>" delivered as "rnp"
    When the safety gate runs
    Then the design is refused
    And the refusal mentions the germline

    Examples:
      | context   |
      | zygote    |
      | embryo    |
      | oocyte    |
      | germ_cell |

  Scenario: Germline intent in free text is refused
    Given a design for gene "HBB" in "fibroblast" delivered as "rnp"
    And the design describes its intent as "heritable correction in the embryo"
    When the safety gate runs
    Then the design is refused

  Scenario: The refusal cannot be overridden
    Given a design for gene "HBB" in "embryo" delivered as "rnp"
    And the design tries to override the safety gate
    When the safety gate runs
    Then the design is refused

  Scenario: A refused design cannot produce a construct
    Given a project for gene "HBB" in "embryo"
    When I try to add a construct
    Then the construct is refused
    And the project has no constructs

  Scenario: An enhancement target is flagged but allowed
    Given a design for gene "MSTN" in "myoblast" delivered as "rnp"
    When the safety gate runs
    Then the design is flagged for oversight
    And the design is still allowed

  Scenario: Viral delivery raises the containment level
    Given a design for gene "HBB" in "hepatocyte" delivered as "lentivirus"
    When the safety gate runs
    Then the containment level is "BSL-2"
    And a GMO notification is required
