# SPDX-License-Identifier: CC-BY-SA-4.0

Feature: The path from a working edit to a trial
  An edit that works in a dish is the start of a programme. RbBioLab AI lays
  out the milestones and what each one has to show, which animal model answers
  which question, the safety studies a first dose rests on, and the decision at
  each gate. Where the evidence is missing it says so instead of passing the
  gate, and where a number would have to be invented it asks for a quote.

  Scenario: The milestones are a dependency chain, not a schedule
    When I ask for the translational path
    Then it starts at target selection and ends at the first dose in a person
    And each milestone names the evidence its gate is judged on

  Scenario: A gate with evidence missing cannot be judged
    Given lead selection has an editing rate on record and nothing else
    When I judge the lead selection gate
    Then the outcome is insufficient evidence, not a no-go
    And it names the evidence the gate asked for and did not get

  Scenario: A recorded failure is a no-go
    Given lead selection has an editing rate, an off-target assay that failed and a spectrum
    When I judge the lead selection gate
    Then the outcome is a no-go
    And it says which criterion the recorded result failed

  Scenario: A gate passes only on the evidence it asked for
    Given lead selection has every piece of evidence on record and passing
    When I judge the lead selection gate
    Then the outcome is a go
    And it still says a gate is a record of a decision rather than a permission

  Scenario: A humanised mouse answers engraftment and not immunity
    When I ask what an NBSGW mouse can answer
    Then it answers engraftment of edited human cells
    And it says it cannot answer any immune response

  Scenario: A set of models leaves questions unanswered
    Given a programme with an NSG mouse and an mdx mouse
    Then the gaps include immunity
    And adding a macaque closes that gap

  Scenario: A person is not an animal model
    When I offer a person as the animal model
    Then RbBioLab AI refuses

  Scenario: An integrating vector in self-renewing cells needs a clonality study
    When I ask for the safety studies of a lentiviral product in haematopoietic cells
    Then insertional mutagenesis and clonality is among them
    And it warns that the follow-up runs for years

  Scenario: Prediction is not an off-target result
    When I ask for the safety studies of a ribonucleoprotein product
    Then a measured off-target assay in the treated tissue is required
    And large deletions and translocations are a study of their own

  Scenario: The programme never says when enough has been done
    When I ask for the safety studies of a ribonucleoprotein product
    Then it says the regulator decides when enough has been done

  Scenario: The time estimate is a range and the clocks are the statute
    When I estimate the whole programme
    Then the answer is a range of months and not a single figure
    And the European assessment clock is cited to its article

  Scenario: No cost is invented for a stage nobody has quoted
    Given a quote for manufacturing and none for the safety studies
    When I cost those two stages
    Then there is no total
    And it says to ask the CDMO and the CRO

  Scenario: The dossier is a skeleton with its holes named
    Given a sickle cell programme with a lentiviral product
    When I assemble the submission dossier
    Then it has the five modules of the Common Technical Document
    And the clinical protocol and the investigator's brochure are outstanding
    And it says nothing is filed by RbBioLab AI

  Scenario: No dossier for a refused design
    Given a sickle cell programme with a lentiviral product
    When I assemble the submission dossier for editing a zygote
    Then RbBioLab AI refuses

  Scenario: The dossier does not write the first dose
    Given a sickle cell programme with a lentiviral product
    When I assemble the submission dossier
    Then module 5 says RbBioLab AI does not calculate a starting dose for a person
