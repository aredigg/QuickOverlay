// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import OverlayFoundation
import Testing

/// `SampleSeriesTests` guards that times and values belong together.
@Suite struct SampleSeriesTests {
  /// `everyReadingNeedsOneValue(count:)` fails if a damaged file can make values end up at the
  /// wrong time, or crash the app.
  ///
  /// - Parameter count: `Int`. The number of values for three times.
  /// - Throws: An error if the times are refused.
  @Test(arguments: [0, 2, 3, 4])
  func everyReadingNeedsOneValue(count: Int) throws {
    let times = try #require(SampleTimes([1, 2, 3].map { SourceTime(nanoseconds: $0) }))
    let series = SampleSeries(times: times, values: Array(repeating: 0.5, count: count))
    #expect((series != nil) == (count == 3))
  }
}
