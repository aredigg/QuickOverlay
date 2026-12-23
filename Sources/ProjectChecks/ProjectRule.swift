// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

/// `ProjectRule` is one rule that the project must follow.
///
/// ## Purpose
///
/// Lets new rules be added without changing the ones that exist.
protocol ProjectRule: Sendable {
  /// `findings(in:)` looks for places that break the rule.
  ///
  /// - Parameter project: `Project`. Everything that is checked.
  /// - Returns: `[Finding]`. In any order. Empty if the rule is followed everywhere.
  func findings(in project: Project) -> [Finding]
}
