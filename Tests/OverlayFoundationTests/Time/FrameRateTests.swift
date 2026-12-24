// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import OverlayFoundation
import Testing

/// `FrameRateTests` guards that frame rates are exact.
@Suite struct FrameRateTests {
  /// `equalRatesAreEqual()` fails if two videos with the same frame rate seem to differ, because
  /// their files count time in other parts of a second.
  @Test func equalRatesAreEqual() throws {
    let rate = try #require(FrameRate(pictures: 60_000, seconds: 1001))
    #expect(rate == FrameRate(pictures: 120_000, seconds: 2002))
    #expect(rate != FrameRate(pictures: 60, seconds: 1))
    #expect(rate.pictures == 60_000 && rate.seconds == 1001)
    #expect(abs(rate.perSecond - 59.940_059_94) < 1e-8)
  }

  /// `impossibleRatesAreRefused(_:_:)` fails if a damaged file can crash the app.
  ///
  /// - Parameters:
  ///   - pictures: `Int64`. The number of pictures.
  ///   - seconds: `Int64`. How long they last.
  @Test(arguments: [(0, 1), (1, 0), (-25, 1), (25, -1), (.min, .min)] as [(Int64, Int64)])
  func impossibleRatesAreRefused(_ pictures: Int64, _ seconds: Int64) {
    #expect(FrameRate(pictures: pictures, seconds: seconds) == nil)
  }
}
