// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Testing

@testable import ProjectChecks

/// `GuideTests` guards that the guide for developers does not teach what our checks refuse.
@Suite struct GuideTests {
  /// `theExamplesPassOurOwnChecks()` fails if somebody could copy an example from the guide and have
  /// it refused.
  @Test func theExamplesPassOurOwnChecks() async throws {
    let guide = try ProjectFolder.text(of: "Contributions.md")
    let files = guide.matches(of: /```swift\n(?<code>.*?)```/.dotMatchesNewlines())
      .enumerated().map { number, example in
        ProjectFile(path: "Sources/Guide/Example\(number).swift", text: String(example.code))
      }
    #expect(files.count == 2)
    let rules: [any ProjectRule] = [
      LicenseRule(), CommentRule(), DocumentationRule(), ConstructRule(),
    ]
    #expect(await Project(files: files).findings(breaking: rules).map(\.description) == [])
  }
}
