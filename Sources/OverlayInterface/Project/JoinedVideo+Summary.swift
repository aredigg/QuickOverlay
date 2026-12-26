// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import MovieContainer
import Telemetry

extension JoinedVideo {
  /// `summary` describes the recording in one line.
  ///
  /// `String`. The length, the number of files if there are several, the size of the pictures and
  /// the camera, as far as the files tell them.
  var summary: String {
    let pattern: Duration.TimeFormatStyle.Pattern =
      length < .seconds(3600) ? .minuteSecond : .hourMinuteSecond
    let count = parts.count > 1 ? String(localized: .files(count: parts.count)) : nil
    let first = parts.first?.video
    let size = first?.movie.tracks.lazy.compactMap(\.picture).first.map {
      "\($0.width) × \($0.height)"
    }
    let camera = first?.telemetry.camera ?? first?.movie.details.camera
    return [length.formatted(.time(pattern: pattern)), count, size, camera]
      .compactMap(\.self).joined(separator: " · ")
  }
}
