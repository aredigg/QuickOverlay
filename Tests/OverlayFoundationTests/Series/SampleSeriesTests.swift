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

  /// `valuesLieBetweenTheirReadings(moment:value:)` fails if the needle of a gauge jumps from
  /// reading to reading, or if a value is invented outside of the recording.
  ///
  /// - Parameters:
  ///   - moment: `Int64`. In nanoseconds. There are readings after 0, 10 and 30.
  ///   - value: `Double?`. The value there. `nil` outside of the recording.
  /// - Throws: An error if the series is refused.
  @Test(arguments: [(-1, nil), (0, 1), (5, 2), (10, 3), (15, 2.75), (30, 2), (31, nil)])
  func valuesLieBetweenTheirReadings(moment: Int64, value: Double?) throws {
    let series = try #require(series([1.0, 3, 2]))
    #expect(series.value(at: SourceTime(nanoseconds: moment)) == value)
  }

  /// `hugeTimesDoNotCrash()` fails if a damaged file with impossible times can crash the app.
  ///
  /// - Throws: An error if the series is refused.
  @Test func hugeTimesDoNotCrash() throws {
    let times = try #require(SampleTimes([.min, .max].map { SourceTime(nanoseconds: $0) }))
    let series = try #require(SampleSeries(times: times, values: [2.0, 4.0]))
    #expect(series.value(at: SourceTime(nanoseconds: 0)) == 3)
  }

  /// `settingsStayUntilTheNextReading(moment:value:)` fails if a setting changes before the camera
  /// did, or disappears after its last change.
  ///
  /// - Parameters:
  ///   - moment: `Int64`. In nanoseconds. There are readings after 0, 10 and 30.
  ///   - value: `String?`. The setting there. `nil` before the first reading.
  /// - Throws: An error if the series is refused.
  @Test(arguments: [
    (-1, nil), (0, "wide"), (9, "wide"), (10, "linear"), (29, "linear"), (99, "narrow"),
  ])
  func settingsStayUntilTheNextReading(moment: Int64, value: String?) throws {
    let series = try #require(series(["wide", "linear", "narrow"]))
    #expect(series.reading(at: SourceTime(nanoseconds: moment)) == value)
  }

  /// `readingsAreNeverChanged()` fails if a recorded value comes back with a rounding error.
  ///
  /// - Throws: An error if the series is refused.
  @Test func readingsAreNeverChanged() throws {
    let places = [(59.123456789012345, 10.1), (-33.3, 151.000000000001), (0.1, -0.1)]
      .compactMap { Coordinate(latitude: $0.0, longitude: $0.1) }
    let series = try #require(series(places))
    #expect(series.times.moments.map { series.value(at: $0) } == places)
  }

  /// `series(_:)` joins values with readings after 0, 10 and 30 nanoseconds.
  ///
  /// - Parameter values: `[Value]`. Three values.
  /// - Returns: `SampleSeries<Value>?`. `nil` if there are not three values.
  private func series<Value>(_ values: [Value]) -> SampleSeries<Value>? {
    SampleTimes([0, 10, 30].map { SourceTime(nanoseconds: $0) })
      .flatMap { SampleSeries(times: $0, values: values) }
  }
}
