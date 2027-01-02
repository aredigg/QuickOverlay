// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import MediaPipeline
import OverlayModel
import OverlayRendering
import SwiftUI

/// `PreviewArea` is the place for the video in the window.
///
/// ## Purpose
///
/// Shows the recording that the user has chosen. If this is not possible, it tells why, and what
/// can be done. It also finds out then whether the files are still there, because the list must
/// tell the same.
struct PreviewArea: View {
  /// `workspace` holds the project.
  ///
  /// `ProjectWorkspace`. The view follows it.
  private let workspace: ProjectWorkspace

  /// `init(_:)` creates the view.
  ///
  /// - Parameter workspace: `ProjectWorkspace`. Holds the project.
  init(_ workspace: ProjectWorkspace) {
    self.workspace = workspace
  }

  /// `body` is the video on black, or a message.
  ///
  /// `some View`. While another recording is being opened, both are here. The one that is seen
  /// already covers the new one. Whatever else appears does not change the size of the video. The
  /// wheel has a background, because a video can be as bright as the wheel.
  var body: some View {
    let preview = workspace.preview
    ZStack {
      Color.black
      ForEach([preview.next, preview.visible].compactMap(\.self)) { clip in
        ScreenView(clip) { workspace.add($0, at: $1, in: clip.size.space) }
      }
    }
    .overlay {
      ZStack {
        if preview.isWaiting {
          ProgressView()
            .padding()
            .background(.regularMaterial, in: .circle)
            .appearsLate()
        }
      }
      .animation(.default, value: preview.isWaiting)
    }
    .overlay { message }
    .onChange(of: preview.problem == nil) { _, isFine in
      if !isFine { workspace.media.check() }
    }
    .environment(\.colorScheme, .dark)
  }

  /// `message` tells why there is no video.
  ///
  /// `some View`. Nothing if all is well.
  @ViewBuilder private var message: some View {
    let clip = workspace.shown
    if let closed = clip.flatMap({ ClosedFile(in: $0, of: workspace.media) }) {
      ExplanationView(closed.problem) { closed.button(in: workspace) }
    } else if let problem = workspace.preview.problem {
      ExplanationView(problem) { EmptyView() }
    }
  }
}
