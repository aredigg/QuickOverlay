// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import CoreMedia
import CoreVideo
import TestSupport
import Testing

@testable import MediaPipeline

/// `MediaTimeTests` checks the times that macOS writes on the pictures of a film.
@Suite struct MediaTimeTests {
  /// `theTimeOfAPictureIsRead()` fails if the app takes a picture for another one, because it
  /// overlooks or misreads the time.
  ///
  /// - Throws: `any Error`. If there is not enough memory.
  @Test func theTimeOfAPictureIsRead() throws {
    let picture = try TestFootage().picture(width: 16, height: 16) { _, _ in 0 }
    #expect(picture.movieTime == nil)
    let notes: [(note: CFTypeRef, time: CMTime?)] = [
      (
        ["TimeValue": 3003, "TimeScale": 60_000] as CFDictionary,
        CMTime(value: 3003, timescale: 60_000)
      ),
      (
        ["TimeValue": 1 << 40, "TimeScale": 1] as CFDictionary, CMTime(value: 1 << 40, timescale: 1)
      ),
      (["TimeValue": 3003] as CFDictionary, nil),
      (["TimeValue": 3003, "TimeScale": 1 << 40] as CFDictionary, nil),
      ("3003" as CFString, nil),
    ]
    for (note, time) in notes {
      picture.withUnsafeBuffer {
        CVBufferSetAttachment($0, kCVBufferMovieTimeKey, note, .shouldPropagate)
      }
      #expect(picture.movieTime == time, "\(note)")
    }
  }
}
