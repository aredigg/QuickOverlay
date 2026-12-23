// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import CoreMedia
import OverlayFoundation
import TestSupport
import Testing

/// `VideoTimeTests` guards that values are shown on the right frame.
@Suite struct VideoTimeTests {
  /// `everyFrameComesBackUnchanged(timescale:length:)` fails if a frame can turn into its neighbor.
  ///
  /// Most frame times are not whole nanoseconds. Rounding down, for example, gives the frame
  /// before. The frames cover every fraction that the frame rate can give, at the start of a video
  /// and after twelve hours.
  ///
  /// - Parameters:
  ///   - timescale: `CMTimeScale`. The number of parts that the video divides a second into.
  ///   - length: `Int64`. The length of a frame in such parts.
  @Test(arguments: [
    (24_000, 1001), (24, 1), (25, 1), (30_000, 1001), (30, 1), (50, 1), (60_000, 1001), (60, 1),
    (90_000, 3003), (120_000, 1001), (240_000, 1001), (240, 1), (600, 25), (1_000_000_000, 7),
  ])
  func everyFrameComesBackUnchanged(timescale: CMTimeScale, length: Int64) {
    let later = 12 * 3600 * Int64(timescale)
    let wrong = (0..<min(Int64(timescale), 240_000)).flatMap { frame in
      [frame * length, later + frame * length].filter { value in
        let time = CMTime(value: value, timescale: timescale)
        return VideoTime(time)?.mediaTime(timescale: timescale) != time
      }
    }
    #expect(wrong.isEmpty)
  }

  /// `conversionIsAsExactAsApples()` fails if the fast calculation differs from Apple's slower one.
  ///
  /// Both directions are compared for random times, also negative ones and halves, which are
  /// rounded away from zero.
  @Test func conversionIsAsExactAsApples() {
    var generator = SeededGenerator(seed: 1)
    let wrong = (0..<50_000).filter { _ in
      let finest = CMTimeScale.max >> CMTimeScale.random(in: 0...30, using: &generator)
      let value = Int64.max >> Int64.random(in: 0...62, using: &generator)
      let time = CMTime(
        value: .random(in: -value...value, using: &generator),
        timescale: .random(in: 1...finest, using: &generator)
      )
      let exact = time.convertScale(1_000_000_000, method: .roundHalfAwayFromZero)
      let back = exact.convertScale(time.timescale, method: .roundHalfAwayFromZero)
      guard exact.isNumeric, back.isNumeric else { return VideoTime(time) != nil }
      return VideoTime(time)?.nanoseconds != exact.value
        || VideoTime(nanoseconds: exact.value).mediaTime(timescale: time.timescale) != back
    }
    #expect(wrong.isEmpty)
  }

  /// `unusableTimesAreRefused(_:)` fails if a damaged file can crash the app or give a false time.
  ///
  /// - Parameter time: `CMTime`. Not a number, without parts, or further away than 292 years. Some
  ///   are built from raw values, because Apple's own functions do not check those.
  @Test(
    arguments: [
      .invalid, .indefinite, .positiveInfinity, .negativeInfinity,
      CMTime(value: 1, timescale: 600, flags: [.valid, .positiveInfinity], epoch: 0),
      CMTime(value: 1, timescale: 0, flags: .valid, epoch: 0),
      CMTime(value: 1, timescale: -600, flags: .valid, epoch: 0),
      CMTime(value: .max, timescale: 1), CMTime(value: .min, timescale: 1),
      CMTime(value: 9_223_372_036_855, timescale: 1000),
    ] as [CMTime])
  func unusableTimesAreRefused(_ time: CMTime) {
    #expect(VideoTime(time) == nil)
  }

  /// `unusableTimescalesAreRefused(_:)` fails if a damaged track can crash the app.
  ///
  /// - Parameter timescale: `CMTimeScale`. Not positive, or too fine for a time this far away.
  @Test(arguments: [0, -600, .max] as [CMTimeScale])
  func unusableTimescalesAreRefused(_ timescale: CMTimeScale) {
    #expect(VideoTime(nanoseconds: .max).mediaTime(timescale: timescale) == nil)
  }
}
