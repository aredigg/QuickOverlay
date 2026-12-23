// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Testing

@testable import ProjectChecks

/// `VersionRuleTests` guards that the version tells which phase the app is in.
@Suite struct VersionRuleTests {
  /// `lines(for:)` checks an Xcode project while phase 2 is going on.
  ///
  /// One item of phase 1 is being done again, and one of a later phase is completed already, as
  /// happens with early decisions.
  ///
  /// - Parameter version: `String`. The version in the Xcode project.
  /// - Returns: `[Int]`. The lines with a wrong version.
  private func lines(for version: String) -> [Int] {
    let list = """
      - ☑ ☑ ☑ **0.1** Prepare it.
      - ☑ ☑ ☐ **1.12** Build it.
      - ☑ ☐ ☐ **2.1** Read it.
      - ☑ ☑ ☑ **10.1** Decide it.
      - ☐ ☐ ☐ **10.2** Show it.
      """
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
  @Test(arguments: ["0.1.1", "0.3.1", "0.2", "0.2.0", "0.20.1", "0.2.1.1", "0.2.1a"])
  func otherVersionsAreFound(_ version: String) {
    #expect(lines(for: version) == [2])
  }
}
