// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import OverlayModel
import SwiftUI

/// `OpeningView` shows how many videos are open already.
///
/// ## Purpose
///
/// Opening hundreds of videos from a slow disk takes a while. The user sees that it goes on, and
/// can stop it. Most of the time it is so quick that this is never seen.
struct OpeningView: View {
  /// `media` opens the videos.
  ///
  /// `ProjectMedia`. Tells how far it is.
  private let media: ProjectMedia

  /// `init(_:)` creates the view.
  ///
  /// - Parameter media: `ProjectMedia`. Opens the videos.
  init(_ media: ProjectMedia) {
    self.media = media
  }

  /// `body` is a bar with a text and a button.
  ///
  /// `some View`. Appears only if the work takes more than half a second.
  var body: some View {
    ZStack {
      if let progress = media.progress {
        HStack(spacing: 16) {
          ProgressView(value: progress.fractionCompleted) { label(progress) }
            .frame(width: 280)
          Button(.cancel, role: .cancel) { media.cancel() }
        }
        .padding(16)
        .glassEffect(in: .rect(cornerRadius: 16))
        .padding(24)
        .transition(
          AsymmetricTransition(
            insertion: OpacityTransition().animation(.default.delay(0.5)),
            removal: OpacityTransition()))
      }
    }
    .animation(.default, value: media.progress == nil)
  }

  /// `label(_:)` says what is going on.
  ///
  /// - Parameter progress: `ProgressManager`. Counts the files.
  /// - Returns: `Text`. While folders are searched, the number of videos is not known yet.
  private func label(_ progress: ProgressManager) -> Text {
    let total = progress.summary(of: \.totalFileCount)
    let opened = progress.summary(of: \.completedFileCount)
    return Text(total == 0 ? .lookingForVideos : .openingVideos(opened: opened, total: total))
  }
}
