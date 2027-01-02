// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import SwiftUI
import Telemetry

/// `InformationPanel` tells what is known about the recording that is seen.
///
/// ## Purpose
///
/// Stands beside the video, because most displays are wide and the video needs the height. Each
/// topic has a field of its own, which the user can close.
struct InformationPanel: View {
  /// `workspace` holds the project.
  ///
  /// `ProjectWorkspace`. The panel follows it.
  private let workspace: ProjectWorkspace

  /// `isVideoOpen` tells whether the field about the video is open.
  ///
  /// `Bool`. The app remembers it for all windows.
  @AppStorage("isVideoFieldOpen") private var isVideoOpen = true

  /// `init(_:)` creates the panel.
  ///
  /// - Parameter workspace: `ProjectWorkspace`. Holds the project.
  init(_ workspace: ProjectWorkspace) {
    self.workspace = workspace
  }

  /// `body` is one field below the other.
  ///
  /// `some View`. Can be scrolled.
  var body: some View {
    Form {
      DisclosureGroup(.video, isExpanded: $isVideoOpen) {
        if let video = workspace.shownVideo {
          Text(verbatim: video.summary).foregroundStyle(.secondary)
        }
      }
    }
    .formStyle(.grouped)
  }
}
