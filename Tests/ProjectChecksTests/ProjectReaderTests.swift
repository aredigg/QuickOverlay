// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import TestSupport
import Testing

@testable import ProjectChecks

/// `ProjectReaderTests` guards that every file of the project reaches the rules.
@Suite struct ProjectReaderTests {
  /// `filesInAllFoldersAreRead()` fails if a file can escape the checks, or if build output is
  /// checked.
  @Test func filesInAllFoldersAreRead() async throws {
    let files = [
      "Todo.md": "# Todo", "Package.swift": "let a = 1", "Sources/A/Inner/B.swift": "let b = 1",
      "Sources/A/C.xcstrings": "{}", "App.xcodeproj/project.pbxproj": "{ }",
      "App/Info.plist": "<plist>",
      "Vendor/lib.a": "compiled",
      ".build/C.swift": "let c = 1", ".hidden.swift": "let d = 1",
      "DerivedData/E.swift": "let e = 1",
    ]
    try await TemporaryFolder.use(with: files) { root in
      let project = try await ProjectReader(root: root).read()
      #expect(
        project.files.map { "\($0.path): \($0.text)" } == [
          "App.xcodeproj/project.pbxproj: { }", "App/Info.plist: <plist>",
          "Package.swift: let a = 1",
          "Sources/A/C.xcstrings: {}", "Sources/A/Inner/B.swift: let b = 1", "Todo.md: # Todo",
          "Vendor/lib.a: ",
        ])
    }
  }

  /// `unreadableFilesAreReported(_:)` fails if a file or a folder can be skipped in silence.
  ///
  /// - Parameter path: `String`. What cannot be read.
  /// - Throws: Errors from Foundation if the files cannot be written.
  @Test(arguments: ["Sources/A.swift", "Sources"])
  func unreadableFilesAreReported(_ path: String) async throws {
    let files = ["Package.swift": "", "Sources/A.swift": ""]
    try await TemporaryFolder.use(with: files) { root in
      let locked = root.appending(path: path).path
      try FileManager.default.setAttributes([.posixPermissions: 0], ofItemAtPath: locked)
      await #expect(throws: CocoaError.self) { try await ProjectReader(root: root).read() }
      try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: locked)
    }
  }

  /// `aFolderWithoutAPackageIsRefused()` fails if the wrong folder is reported as free of faults.
  @Test func aFolderWithoutAPackageIsRefused() async throws {
    try await TemporaryFolder.use(with: ["Todo.md": ""]) { root in
      await #expect(throws: CocoaError.self) { try await ProjectReader(root: root).read() }
    }
  }
}
