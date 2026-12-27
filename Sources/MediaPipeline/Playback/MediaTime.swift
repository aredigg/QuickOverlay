// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import CoreMedia
import CoreVideo
import Foundation
import MovieContainer
import OverlayFoundation
import OverlayRendering

extension CMTime {
  /// `precision` is into how many parts this app divides a second.
  ///
  /// `CMTimeScale`. A billion. Two programs that round the same time differ by one part at most.
  static let precision: CMTimeScale = 1_000_000_000

  /// `microsecond` is much shorter than every picture, but longer than a difference by rounding.
  ///
  /// `CMTime`. A millionth of a second.
  static let microsecond = CMTime(value: 1000, timescale: precision)

  /// `init(_:)` writes a moment in the form that Apple's player uses.
  ///
  /// - Parameter moment: `VideoTime`. The moment. Nothing is rounded.
  init(_ moment: VideoTime) {
    self.init(value: moment.nanoseconds, timescale: Self.precision)
  }
}

extension CVReadOnlyPixelBuffer {
  /// `movieTime` is the moment for which macOS has decoded this picture.
  ///
  /// `CMTime?`. When the picture appears in the film. If the film is played backwards, it is when
  /// the picture disappears. `nil` if macOS did not write it on the picture.
  var movieTime: CMTime? {
    let time = attachment(kCVBufferMovieTimeKey) as? NSDictionary
    guard let value = time?[kCVBufferTimeValueKey] as? NSNumber,
      let scale = (time?[kCVBufferTimeScaleKey] as? NSNumber).flatMap(CMTimeScale.init(exactly:))
    else { return nil }
    return CMTime(value: value.int64Value, timescale: scale)
  }
}

extension PictureTimes {
  /// `detours` are moments to which the player only goes to get rid of old pictures.
  ///
  /// `[CMTime]`. The first one is within the second picture of the recording, and the last one
  /// within the first picture. No other jump goes exactly there.
  var detours: [CMTime] {
    [CMTime(starts[min(1, starts.count - 1)]) + .microsecond, .microsecond]
  }
}
