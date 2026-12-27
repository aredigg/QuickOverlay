// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import OverlayFoundation
import OverlayModel
import SwiftUI
import Telemetry

/// `ClipRow` describes one recording.
///
/// ## Purpose
///
/// Names alone do not help much, because cameras give their files numbers. If a video is missing,
/// this is where the user learns about it, and can show where it is.
struct ClipRow: View {
  /// `clip` is the recording.
  ///
  /// `ProjectClip`. Knows its files, but not what is in them.
  private let clip: ProjectClip

  /// `workspace` holds the open files.
  ///
  /// `ProjectWorkspace`. The row follows it.
  private let workspace: ProjectWorkspace

  /// `init(_:in:)` creates the row.
  ///
  /// - Parameters:
  ///   - clip: `ProjectClip`. The recording.
  ///   - workspace: `ProjectWorkspace`. Holds the open files.
  init(_ clip: ProjectClip, in workspace: ProjectWorkspace) {
    self.clip = clip
    self.workspace = workspace
  }

  /// `body` is the name with the most important details below it.
  ///
  /// `some View`. One row of a list. With a warning and a button if something is wrong. The symbol
  /// of the recording that is seen is filled.
  var body: some View {
    let closed = ClosedFile(in: clip, of: workspace.media)
    let symbol = workspace.shown?.id == clip.id ? "video.fill" : "video"
    HStack {
      Label {
        VStack(alignment: .leading) {
          Text(verbatim: clip.name)
          (closed?.problem.explanation.map { Text($0.problem) } ?? details)
            .font(.callout)
            .foregroundStyle(.secondary)
        }
      } icon: {
        Image(systemName: closed == nil ? symbol : "exclamationmark.triangle.fill")
          .symbolRenderingMode(closed == nil ? nil : .multicolor)
      }
      Spacer()
      if let closed { closed.button(in: workspace) }
    }
    .padding(.vertical, 4)
    .help(hint(closed?.problem.explanation))
  }

  /// `hint(_:)` tells more, as soon as the mouse rests on the row.
  ///
  /// - Parameter explanation: `ErrorExplanation?`. What is wrong. `nil` if all is well.
  /// - Returns: `Text`. Why it is so, and what can be done. Below it is the place of each file.
  private func hint(_ explanation: ErrorExplanation?) -> Text {
    let advice = explanation.map { [String(localized: $0.reason), String(localized: $0.advice)] }
    let places = clip.files.map { $0.place.path(percentEncoded: false) }
    return Text(verbatim: ((advice ?? []) + places).joined(separator: "\n"))
  }

  /// `details` is the line below the name, if nothing is wrong.
  ///
  /// `Text`. Empty, but as high as later, until all files of the recording are open.
  private var details: Text {
    let videos = clip.files.compactMap(workspace.media.video)
    return Text(verbatim: videos.count == clip.files.count ? JoinedVideo(videos).summary : " ")
  }
}
