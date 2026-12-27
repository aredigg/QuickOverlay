// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import OverlayFoundation
import OverlayModel
import SwiftUI

/// `ClosedFile` is a file of a recording that cannot be used.
///
/// ## Purpose
///
/// The user learns what is wrong, and gets a button that does something about it. The list and the
/// place for the video show the same.
@MainActor struct ClosedFile {
  /// `file` is the file.
  ///
  /// `MediaReference`. Tells where it was.
  private let file: MediaReference

  /// `problem` tells why it is closed.
  ///
  /// `any ExplainedError`. Has an explanation for the user.
  let problem: any ExplainedError

  /// `init(in:of:)` looks for the first file that cannot be used.
  ///
  /// The result is `nil` if there is none, and while the files are being opened.
  ///
  /// - Parameters:
  ///   - clip: `ProjectClip`. The recording.
  ///   - media: `ProjectMedia`. Knows which files are open.
  init?(in clip: ProjectClip, of media: ProjectMedia) {
    for file in clip.files {
      guard let problem = media.problem(with: file) else { continue }
      (self.file, self.problem) = (file, problem)
      return
    }
    return nil
  }

  /// `button(in:)` solves the problem.
  ///
  /// - Parameter workspace: `ProjectWorkspace`. Holds the project.
  /// - Returns: `some View`. A button that opens the file if the user has cancelled that before, or
  ///   else lets the user show where it is.
  func button(in workspace: ProjectWorkspace) -> some View {
    problem as? MediaError == .notOpened
      ? Button(.open) { workspace.media.open() }
      : Button(.locate) { workspace.chooseVideos(for: file) }
  }
}
