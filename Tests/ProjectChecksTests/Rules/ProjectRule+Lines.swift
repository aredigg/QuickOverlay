// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

@testable import ProjectChecks

extension ProjectRule {
  /// `lines(in:at:)` checks a single file and lists the lines with faults.
  ///
  /// - Parameters:
  ///   - text: `String`. The content of the file.
  ///   - path: `String`. Where the file is said to be.
  /// - Returns: `[Int]`. The line of each finding, from top to bottom.
  func lines(in text: String, at path: String = "Sources/Sample/Sample.swift") -> [Int] {
    findings(in: Project(files: [ProjectFile(path: path, text: text)])).map(\.position.line)
      .sorted()
  }
}
