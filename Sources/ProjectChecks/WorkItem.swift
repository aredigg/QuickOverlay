// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

/// `WorkItem` is one item in the work list `Todo.md`.
///
/// ## Purpose
///
/// Lets several rules read the state of the work in the same way.
struct WorkItem {
  /// `path` is the file with the work list.
  ///
  /// `String`. Relative to the folder of the project.
  static let path = "Todo.md"

  /// `line` is where the item stands.
  ///
  /// `Int`. Counted from 1.
  let line: Int

  /// `marks` holds what stands in front of the number.
  ///
  /// `String`. Three marks with spaces between them if the item is written correctly.
  let marks: String

  /// `phase` is the phase that the item belongs to.
  ///
  /// `Int`. The first part of its number.
  let phase: Int

  /// `isInProgress` tells if somebody works on the item now.
  ///
  /// `Bool`. `true` if it is started but not completed.
  var isInProgress: Bool {
    marks.contains("☑") && marks.contains("☐")
  }

  /// `items(in:)` reads the work list.
  ///
  /// - Parameter project: `Project`. Everything that is checked.
  /// - Returns: `[WorkItem]`. From top to bottom. Lines without an item number are left out.
  static func items(in project: Project) -> [WorkItem] {
    project.files.filter { $0.path == path }.flatMap { file in
      file.lines.enumerated().compactMap { index, line -> WorkItem? in
        guard
          let found = line.prefixMatch(of: /- (?<marks>.*?) ?\*\*(?<phase>\d+)\.\d+\*\*/),
          let phase = Int(found.phase)
        else { return nil }
        return WorkItem(line: index + 1, marks: String(found.marks), phase: phase)
      }
    }
  }
}
