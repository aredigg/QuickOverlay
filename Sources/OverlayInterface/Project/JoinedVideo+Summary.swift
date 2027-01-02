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
    let count = parts.count > 1 ? String(localized: .files(count: parts.count)) : nil
    return [lengthText, count, sizeText, camera].compactMap(\.self).joined(separator: " · ")
  }

  /// `lengthText` is how long the recording takes.
  ///
  /// `String`. Minutes and seconds, and hours if there are any.
  var lengthText: String {
    length.formatted(.time(pattern: length < .seconds(3600) ? .minuteSecond : .hourMinuteSecond))
  }

  /// `sizeText` is the size of the pictures.
  ///
  /// `String?`. Width and height in pixels. `nil` if there are none.
  var sizeText: String? {
    parts.first?.video.pictures?.picture.map { "\($0.width) × \($0.height)" }
  }

  /// `camera` is the model of the camera.
  ///
  /// `String?`. `nil` if the files do not tell it.
  var camera: String? {
    let first = parts.first?.video
    return first?.telemetry.camera ?? first?.movie.details.camera
  }
}
