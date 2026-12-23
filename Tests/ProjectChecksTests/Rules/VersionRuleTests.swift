// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Testing

@testable import ProjectChecks

/// `VersionRuleTests` guards that the version tells which phase the app is in.
@Suite struct VersionRuleTests {
  /// `lines(for:list:)` checks an Xcode project against a work list.
  ///
  /// - Parameters:
  ///   - version: `String`. The version in the Xcode project.
  ///   - list: `String`. The work list. Leave it out for one from the middle of phase 2, where one
  ///     item of phase 1 is done again, and later phases have an early decision and an early trial.
  /// - Returns: `[Int]`. The lines with a wrong version.
  private func lines(
    for version: String,
    list: String = """
    - ☑ ☑ ☑ **0.1** Prepare it.
    - ☑ ☑ ☐ **1.12** Build it.
    - ☐ ☐ ☐ **2.1** Read it.
    - ☑ ☐ ☐ **2.2** Read more of it.
    - ☐ ☐ ☐ **3.1** Draw it.
    - ☑ ☑ ☑ **10.1** Decide it.
    - ☑ ☐ ☐ **11.1** Try it.
    - ☐ ☐ ☐ **12.1** Publish it.
    """
  ) -> [Int] {
    let settings = "{\n  MARKETING_VERSION = \(version);\n}"
    let project = Project(files: [
      ProjectFile(path: "Todo.md", text: list),
      ProjectFile(path: "App.xcodeproj/project.pbxproj", text: settings),
    ])
    return VersionRule().findings(in: project).map(\.position.line)
  }

  /// `versionsOfTheCurrentPhasePass(_:)` fails if a correct version is reported.
  ///
  /// - Parameter version: `String`. A version that can be used in phase 2, or after all phases.
  @Test(arguments: ["0.2.1", "0.2.14", "1.0.0", "1.1.0"])
  func versionsOfTheCurrentPhasePass(_ version: String) {
    #expect(lines(for: version).isEmpty)
  }

  /// `otherVersionsAreFound(_:)` fails if a phase can begin without a new version.
  ///
  /// - Parameter version: `String`. A version that is wrong in phase 2.
  @Test(arguments: [
    "0.1.1", "0.3.1", "0.2", "0.2.0", "0.10.1", "0.11.1", "0.20.1", "0.2.1.1", "0.2.1a",
  ])
  func otherVersionsAreFound(_ version: String) {
    #expect(lines(for: version) == [2])
  }

  /// `improvementsKeepTheVersion(_:)` fails if the version must go back when something in a finished
  /// phase is improved before the next phase begins.
  ///
  /// - Parameter version: `String`. A version that is wrong after phase 1.
  @Test(arguments: ["0.0.1", "0.2.1"])
  func improvementsKeepTheVersion(_ version: String) {
    let list = """
      - ☑ ☐ ☐ **0.1** Prepare it better.
      - ☑ ☑ ☑ **1.12** Build it.
      - ☐ ☐ ☐ **2.1** Read it.
      """
    #expect(lines(for: "0.1.1", list: list).isEmpty)
    #expect(lines(for: version, list: list) == [2])
  }

  /// `completeListsAreInTheLastPhase()` fails if the version is no longer checked when everything in
  /// the list is done.
  @Test func completeListsAreInTheLastPhase() {
    let list = """
      - ☑ ☑ ☑ **0.1** Prepare it.
      - ☑ ☑ ☑ **1.1** Build it.
      """
    #expect(lines(for: "0.1.1", list: list).isEmpty)
    #expect(lines(for: "0.0.1", list: list) == [2])
  }
}
