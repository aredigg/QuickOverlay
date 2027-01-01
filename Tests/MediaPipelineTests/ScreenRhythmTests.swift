// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Testing

@testable import MediaPipeline

/// `ScreenRhythmTests` guards that the app knows how fast the screen is.
@Suite struct ScreenRhythmTests {
  /// `theRhythmIsFound(steps:interval:)` fails if a missed picture or a rest is taken for a slow
  /// screen, or if a screen that has become slower or faster is not followed.
  ///
  /// - Parameters:
  ///   - steps: `[Double]`. The thousandths of a second between the pictures.
  ///   - interval: `Double?`. What must be found.
  @Test(
    arguments: [
      ([], nil), ([14], 14), ([14, 14, 28, 14], 14), ([14, 14, 14, 900], 14),
      ([8, 8, 17, 17, 17, 17], 17), ([17, 17, 17, 8], 8), ([14, 0, 14], 14), ([14, -5, 14], 14),
    ] as [([Double], Double?)])
  func theRhythmIsFound(steps: [Double], interval: Double?) {
    var (rhythm, moment) = (ScreenRhythm(), 5000.0)
    rhythm.add(moment / 1000)
    for step in steps {
      moment += step
      rhythm.add(moment / 1000)
    }
    #expect(rhythm.interval.map { ($0 * 1000).rounded() } == interval)
  }
}
