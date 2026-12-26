// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import MovieContainer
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
  /// `ClosedFile` is a file of the recording that cannot be used.
  ///
  /// ## Purpose
  ///
  /// The row shows what is wrong, and a button that does something about it.
  private struct ClosedFile {
    /// `file` is the file.
    ///
    /// `MediaReference`. Tells where it was.
    let file: MediaReference

    /// `problem` tells why it is closed.
    ///
    /// `any ExplainedError`. Has an explanation for the user.
    let problem: any ExplainedError
  }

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
  /// `some View`. One row of a list. With a warning and a button if something is wrong.
  var body: some View {
    let closed = closed
    HStack {
      Label {
        VStack(alignment: .leading) {
          Text(verbatim: clip.name)
          (closed?.problem.explanation.map { Text($0.problem) } ?? details)
            .font(.callout)
            .foregroundStyle(.secondary)
        }
      } icon: {
        Image(systemName: closed == nil ? "video" : "exclamationmark.triangle.fill")
          .symbolRenderingMode(closed == nil ? nil : .multicolor)
      }
      Spacer()
      if let closed { button(for: closed) }
    }
    .padding(.vertical, 4)
    .help(hint(closed?.problem.explanation))
  }

  /// `closed` is the first file of the recording that cannot be used.
  ///
  /// `ClosedFile?`. `nil` if there is none, and while the files are being opened.
  private var closed: ClosedFile? {
    clip.files.lazy.compactMap { file in
      workspace.media.problem(with: file).map { ClosedFile(file: file, problem: $0) }
    }.first
  }

  /// `button(for:)` solves the problem.
  ///
  /// - Parameter closed: `ClosedFile`. The file that cannot be used.
  /// - Returns: `some View`. A button that opens the file if the user has cancelled that before, or
  ///   else lets the user show where it is.
  private func button(for closed: ClosedFile) -> some View {
    closed.problem as? MediaError == .notOpened
      ? Button(.open) { workspace.media.open() }
      : Button(.locate) { workspace.chooseVideos(for: closed.file) }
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
  /// `Text`. The length, the size and the camera, as far as the files tell them. Empty, but as high
  /// as later, while the files are being opened.
  private var details: Text {
    let videos = clip.files.compactMap(workspace.media.video)
    guard let first = videos.first else { return Text(verbatim: " ") }
    let length = videos.reduce(Duration.zero) { $0 + $1.movie.length }
    let pattern: Duration.TimeFormatStyle.Pattern =
      length < .seconds(3600) ? .minuteSecond : .hourMinuteSecond
    let size = first.movie.tracks.lazy.compactMap(\.picture).first.map {
      "\($0.width) × \($0.height)"
    }
    let camera = first.telemetry.camera ?? first.movie.details.camera
    let known = [length.formatted(.time(pattern: pattern)), size, camera].compactMap(\.self)
    return Text(verbatim: known.formatted(.list(type: .and, width: .narrow)))
  }
}
