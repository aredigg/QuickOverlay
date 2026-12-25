// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import OverlayModel
import SwiftUI

/// `ClipList` shows all recordings of a project.
///
/// ## Purpose
///
/// The user sees which videos are open, and in which order they are played.
struct ClipList: View {
  /// `workspace` holds the project.
  ///
  /// `ProjectWorkspace`. The list follows it.
  private let workspace: ProjectWorkspace

  /// `init(_:)` creates the list.
  ///
  /// - Parameter workspace: `ProjectWorkspace`. Holds the project.
  init(_ workspace: ProjectWorkspace) {
    self.workspace = workspace
  }

  /// `body` is one row for each recording.
  ///
  /// `some View`. Can be scrolled.
  var body: some View {
    let media = workspace.media
    List(workspace.project.snapshot.clips) { clip in
      ClipRow(
        name: clip.name, videos: clip.files.compactMap(media.video),
        problem: clip.files.lazy.compactMap(media.problem).first)
    }
  }
}
