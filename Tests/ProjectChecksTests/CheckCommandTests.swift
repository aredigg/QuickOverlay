// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import TestSupport
import Testing

@testable import ProjectChecks

/// `CheckCommandTests` guards what a developer or a script sees when the checks are run.
@Suite struct CheckCommandTests {
  /// `manifest` is a package manifest without faults.
  ///
  /// `String`. The version of the tools, the license notice and nothing else.
  private let manifest =
    "// swift-tools-version: 6.4\n" + LicenseRule.notice.joined(separator: "\n") + "\n"

  /// `run(on:expecting:)` starts the command in a process of its own.
  ///
  /// - Parameters:
  ///   - files: `[String: String]`. The content of each file in the project by its path.
  ///   - condition: `ExitTest.Condition`. How the process must end.
  /// - Returns: `[String]`. All lines that were written, first ordinary output and then errors.
  /// - Throws: Errors from Foundation if the files cannot be written.
  private func run(
    on files: [String: String], expecting condition: ExitTest.Condition
  ) async throws -> [String] {
    var output: [UInt8] = []
    try await TemporaryFolder.use(with: files) { root in
      let result = await #expect(
        processExitsWith: condition,
        observing: [\.standardOutputContent, \.standardErrorContent]
      ) { [path = root.path as String] in
        #expect(FileManager.default.changeCurrentDirectoryPath(path))
        await CheckCommand.main()
      }
      output = (result?.standardOutputContent ?? []) + (result?.standardErrorContent ?? [])
    }
    return String(decoding: output, as: UTF8.self).split(separator: "\n").map(String.init)
  }

  /// `aCleanProjectSucceeds()` fails if a script stops although nothing is wrong.
  @Test func aCleanProjectSucceeds() async throws {
    let files = ["Package.swift": manifest, "README.md": "# Title"]
    let lines = try await run(on: files, expecting: .success)
    #expect(lines == ["2 files checked. No faults found."])
  }

  /// `faultsAreListedInOrder()` fails if a rule is left out, if the list is mixed up, or if a script
  /// goes on although something is wrong.
  @Test func faultsAreListedInOrder() async throws {
    let code = """

      import SwiftUI
      let size = list.first! // why
      """
    let files = [
      "Package.swift": manifest,
      "Sources/B/B.swift": LicenseRule.notice.joined(separator: "\n") + "\n" + code,
      "Sources/A/A.swift": "",
      "Todo.md": "- ☐ ☑ ☐ **1.1** Build it.",
    ]
    let lines = try await run(on: files, expecting: .exitCode(1))
    #expect(
      lines.map { $0.split(separator: ": ")[0] } == [
        "Sources/A/A.swift:1:1", "Sources/B/B.swift:5:8", "Sources/B/B.swift:6:5",
        "Sources/B/B.swift:6:5", "Sources/B/B.swift:6:22", "Sources/B/B.swift:6:24",
        "Todo.md:1:3", "4 files checked. 7 faults found.",
      ])
  }

  /// `theWrongFolderFails()` fails if a mistake in the call looks like a clean project.
  @Test func theWrongFolderFails() async throws {
    let lines = try await run(on: [:], expecting: .exitCode(2))
    #expect(lines.count == 1 && lines[0].contains("Package.swift"))
  }
}
