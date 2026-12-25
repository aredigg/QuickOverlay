// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

/// `VersionRule` requires that the version of the app follows the phases of the plan.
///
/// ## Purpose
///
/// A version tells everyone how far the work has come. It is easy to forget when a phase begins.
struct VersionRule: ProjectRule {
  /// `findings(in:)` compares the version in the Xcode project with the work list.
  ///
  /// - Parameter project: `Project`. Everything that is checked.
  /// - Returns: `[Finding]`. One for each place with a wrong version. Empty if no item in the work
  ///   list is started.
  func findings(in project: Project) -> [Finding] {
    guard let phase = currentPhase(of: WorkItem.items(in: project)) else { return [] }
    return project.files.filter { $0.fileExtension == "pbxproj" }.flatMap { file in
      file.lines.enumerated().compactMap { index, line -> Finding? in
        guard let found = line.firstMatch(of: /MARKETING_VERSION = (?<version>.*);/),
          !isValid(found.version, in: phase)
        else { return nil }
        return Finding(
          path: file.path,
          position: SourcePosition(line: index + 1, column: 1),
          message:
            "The work is in phase \(phase), so the version must be 0.\(phase).1, 0.\(phase).2 and so on."
        )
      }
    }
  }

  /// `currentPhase(of:)` finds out how far the work has come.
  ///
  /// A phase begins when everything before it is at least started. Single items of later phases can
  /// be done before that, for example decisions. Improving something in an earlier phase changes
  /// nothing.
  ///
  /// - Parameter work: `[WorkItem]`. The whole work list.
  /// - Returns: `Int?`. The latest phase that has begun. `nil` if nothing is started.
  private func currentPhase(of work: [WorkItem]) -> Int? {
    let firstOpen = work.filter { !$0.isStarted }.map(\.phase).min() ?? .max
    return work.filter { $0.isStarted && $0.phase <= firstOpen }.map(\.phase).max()
  }

  /// `isValid(_:in:)` judges a version.
  ///
  /// - Parameters:
  ///   - version: `Substring`. The version in the Xcode project.
  ///   - phase: `Int`. The phase that the work is in.
  /// - Returns: `Bool`. `true` for 0, the phase and a number from 1, and for all versions from
  ///   1.0.0.
  private func isValid(_ version: Substring, in phase: Int) -> Bool {
    let numbers = version.split(separator: ".", omittingEmptySubsequences: false)
      .map { Int($0) ?? -1 }
    return numbers[0] > 0
      || (numbers.count == 3 && numbers[0] == 0 && numbers[1] == phase && numbers[2] > 0)
  }
}
