// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import MovieContainer
import SwiftUI
import Telemetry

/// `ClipRow` describes one recording.
///
/// ## Purpose
///
/// Names alone do not help much, because cameras give their files numbers.
struct ClipRow: View {
  /// `name` is what the user calls the recording.
  ///
  /// `String`. The name of its first file.
  let name: String

  /// `videos` are the open files of the recording.
  ///
  /// `[RecordedVideo]`. Empty while they are being opened.
  let videos: [RecordedVideo]

  /// `body` is the name with the most important details below it.
  ///
  /// `some View`. One row of a list.
  var body: some View {
    Label {
      VStack(alignment: .leading) {
        Text(verbatim: name)
        Text(verbatim: details.formatted(.list(type: .and, width: .narrow)))
          .font(.callout)
          .foregroundStyle(.secondary)
      }
    } icon: {
      Image(systemName: "video")
    }
    .padding(.vertical, 4)
  }

  /// `details` are the length, the size and the camera.
  ///
  /// `[String]`. Only what the files tell.
  private var details: [String] {
    let length = videos.reduce(Duration.zero) { $0 + $1.movie.length }
    let pattern: Duration.TimeFormatStyle.Pattern =
      length < .seconds(3600) ? .minuteSecond : .hourMinuteSecond
    let size = videos.first?.movie.tracks.lazy.compactMap(\.picture).first.map {
      "\($0.width) × \($0.height)"
    }
    let camera = videos.first.flatMap { $0.telemetry.camera ?? $0.movie.details.camera }
    return [length.formatted(.time(pattern: pattern)), size, camera].compactMap(\.self)
  }
}
