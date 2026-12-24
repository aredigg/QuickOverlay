// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

/// `CommentRule` forbids comments that do not document a declaration.
///
/// ## Purpose
///
/// Unclear code is rewritten or explained in the documentation above, not commented inside.
struct CommentRule: ProjectRule {
  /// `findings(in:)` looks for comments inside code, behind code and between declarations.
  ///
  /// - Parameter project: `Project`. Everything that is checked.
  /// - Returns: `[Finding]`. One for each comment. The lines of the license notice are left out,
  ///   because ``LicenseRule`` checks them.
  func findings(in project: Project) -> [Finding] {
    project.files.flatMap { file in
      let noticeEnd = LicenseRule.linesAbove(in: file) + LicenseRule.notice.count
      return (file.source?.looseComments ?? [])
        .filter { $0.position.line > noticeEnd }
        .map { comment in
          Finding(
            path: file.path,
            position: comment.position,
            message: """
              This comment does not document a declaration. Explain it in the documentation \
              above, or make the code clearer.
              """
          )
        }
    }
  }
}
