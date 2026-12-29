# SPDX-License-Identifier: CC-BY-SA-4.0

Feature: What the first stable release promises
  A plug-in written today should still load after the next release, and a
  project file saved today should still open. Those are the two promises a 1.0
  makes, and this is where they are checked.

  Scenario: The plug-in interfaces are frozen and say what they take
    When I ask what can be extended
    Then every extension point says what it receives and what it must return
    And it says what the freeze does not cover

  Scenario: A plug-in from another major version is refused with a reason
    When a plug-in declares API version "2.0"
    Then it is refused and told which side differs

  Scenario: An old project file opens
    Given a project file written by an older version
    When I open it
    Then it is upgraded and the trail records that the shape changed

  Scenario: A project file from a newer version is not guessed at
    Given a project file written by a later version than this one
    When I open it
    Then it refuses and says to upgrade the application

  Scenario: The performance targets are stated, not implied
    When I ask what performance is expected
    Then every measurement the harness takes has a floor

  Scenario: A release is built from a tag and published by a person
    When I read the release workflow
    Then it builds both artefacts and leaves a draft release
    And it fails a tag that disagrees with the version in the source

  Scenario: An unsigned build says so
    When I read the release workflow
    Then the release notes say when an artefact is unsigned
    And every secret it reads is documented for whoever has to add it

  Scenario: A package brings its own interpreter
    When I read the packaging scripts
    Then the launcher runs the interpreter inside the package
    And the graphics stack is left to the host
