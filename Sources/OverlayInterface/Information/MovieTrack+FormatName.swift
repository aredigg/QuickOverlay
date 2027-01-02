// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import MovieContainer
import OverlayFoundation

extension MovieTrack {
  /// `formatName` is how the pictures are encoded.
  ///
  /// `String?`. The usual name, such as "HEVC". The code in the file if the app does not know it.
  /// `nil` if the file does not tell.
  var formatName: String? {
    let name: LocalizedStringResource? =
      switch format {
      case "hvc1", "hev1": .formatHEVC
      case "avc1", "avc3": .formatH264
      case "dvh1", "dvhe": .formatDolbyVision
      case "av01": .formatAV1
      case "apco", "apcs", "apcn", "apch", "ap4h", "ap4x": .formatProRes
      case "mp4v": .formatMPEG4
      case "jpeg", "mjpa", "mjpb": .formatMotionJPEG
      default: nil
      }
    return name.map { String(localized: $0) } ?? format?.description
  }
}
