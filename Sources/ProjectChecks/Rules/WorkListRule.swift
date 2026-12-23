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

  /// `findings(in:)` looks for items with missing or misplaced marks.
  ///
  /// - Parameter project: `Project`. Everything that is checked.
  /// - Returns: `[Finding]`. One for each item.
  func findings(in project: Project) -> [Finding] {
    WorkItem.items(in: project).filter { !Self.validMarks.contains($0.marks) }.map { item in
      Finding(
        path: WorkItem.path,
        position: SourcePosition(line: item.line, column: 3),
        message: "Three marks are needed, set in the order started, tested, completed."
      )
    }
  }
}
