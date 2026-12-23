// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

/// `WorkListRule` requires that the marks in the work list are set in order.
///
/// ## Purpose
///
/// An item that is completed but not tested would give a false picture of the project.
struct WorkListRule: ProjectRule {
  /// `validMarks` holds every allowed state of an item.
  ///
  /// `Set<String>`. Started comes before tested, and tested comes before completed.
  private static let validMarks: Set<String> = ["☐ ☐ ☐", "☑ ☐ ☐", "☑ ☑ ☐", "☑ ☑ ☑"]

  /// `findings(in:)` looks for items in `Todo.md` with missing or misplaced marks.
  ///
  /// - Parameter project: `Project`. Everything that is checked.
  /// - Returns: `[Finding]`. One for each item. Lines without an item number are ignored.
  func findings(in project: Project) -> [Finding] {
    project.files.filter { $0.path == "Todo.md" }.flatMap { file in
      let lines = file.text.split(separator: "\n", omittingEmptySubsequences: false)
      return lines.indices.compactMap { index -> Finding? in
        guard let item = lines[index].prefixMatch(of: /- (?<marks>.*?) ?\*\*\d+\.\d+\*\*/),
          !Self.validMarks.contains(String(item.marks))
        else { return nil }
        return Finding(
          path: file.path,
          position: SourcePosition(line: index + 1, column: 3),
          message: "Three marks are needed, set in the order started, tested, completed."
        )
      }
    }
  }
}
