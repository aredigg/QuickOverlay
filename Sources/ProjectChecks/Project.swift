// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

/// `Project` is everything that is checked.
///
/// ## Purpose
///
/// Lets a rule compare files with each other, not only look at one at a time.
struct Project: Sendable {
  /// `files` holds all files of the project.
  ///
  /// `[ProjectFile]`. Sorted by path.
  let files: [ProjectFile]

  /// `findings(breaking:)` checks several rules at the same time.
  ///
  /// - Parameter rules: `[any ProjectRule]`. The rules to check.
  /// - Returns: `[Finding]`. Sorted by file and by place in the file.
  func findings(breaking rules: [any ProjectRule]) async -> [Finding] {
    await withTaskGroup(of: [Finding].self) { group in
      for rule in rules {
        group.addTask { rule.findings(in: self) }
      }
      return await group.reduce(into: []) { $0 += $1 }.sorted {
        ($0.path, $0.position.line, $0.position.column, $0.message)
          < ($1.path, $1.position.line, $1.position.column, $1.message)
      }
    }
  }
}
