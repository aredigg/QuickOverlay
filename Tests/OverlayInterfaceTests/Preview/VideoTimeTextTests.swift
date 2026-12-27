// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import OverlayFoundation
import Testing

@testable import OverlayInterface

/// `VideoTimeTextTests` guards that the user reads the right time beside the video.
@Suite struct VideoTimeTextTests {
  /// `theTimeIsNeverAheadOfThePicture(_:_:)` fails if a time is rounded up, or if a number is
  /// missing in it.
  ///
  /// - Parameters:
  ///   - nanoseconds: `Int64`. The moment.
  ///   - text: `String`. What people expect.
  @Test(
    arguments: [
      (0, "0:00.00"), (12_345_678_901, "0:12.34"), (59_999_999_999, "0:59.99"),
      (60_000_000_000, "1:00.00"), (754_050_000_000, "12:34.05"),
    ] as [(Int64, String)])
  func theTimeIsNeverAheadOfThePicture(_ nanoseconds: Int64, _ text: String) {
    let moment = VideoTime(nanoseconds: nanoseconds)
    #expect(moment.clockText(withHours: false, in: Locale(identifier: "en_US")) == text)
  }

  /// `longVideosHaveHours(_:_:)` fails if hours are missing, or if the time becomes shorter than
  /// the length of the video that stands beside it.
  ///
  /// - Parameters:
  ///   - nanoseconds: `Int64`. The moment.
  ///   - text: `String`. What people expect.
  @Test(
    arguments: [
      (0, "0:00:00.00"), (3_599_999_999_999, "0:59:59.99"), (36_061_000_000_000, "10:01:01.00"),
    ] as [(Int64, String)])
  func longVideosHaveHours(_ nanoseconds: Int64, _ text: String) {
    let moment = VideoTime(nanoseconds: nanoseconds)
    #expect(moment.clockText(withHours: true, in: Locale(identifier: "en_US")) == text)
  }

  /// `theTimeLooksAsAtHome()` fails if the decimal separator is not the one of the user's region.
  @Test func theTimeLooksAsAtHome() {
    let moment = VideoTime(nanoseconds: 12_340_000_000)
    #expect(moment.clockText(withHours: false, in: Locale(identifier: "nb_NO")) == "0:12,34")
  }

  /// `theTimeCanBeSpoken(_:_:)` fails if VoiceOver reads a time that nobody understands.
  ///
  /// - Parameters:
  ///   - nanoseconds: `Int64`. The moment.
  ///   - text: `String`. What people expect.
  @Test(
    arguments: [
      (0, "0.00 seconds"), (12_345_678_901, "12.34 seconds"),
      (3_723_456_000_000, "1 hour, 2 minutes, 3.45 seconds"),
    ] as [(Int64, String)])
  func theTimeCanBeSpoken(_ nanoseconds: Int64, _ text: String) {
    let moment = VideoTime(nanoseconds: nanoseconds)
    #expect(moment.spokenText(in: Locale(identifier: "en_US")) == text)
  }
}
