// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import OverlayFoundation
import TestSupport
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
    let vectors = try #require(self.series([1.0, 3, 2].map { SIMD3($0, -$0, 2 * $0) }))
    #expect(
      vectors.value(at: SourceTime(nanoseconds: moment)) == value.map { SIMD3($0, -$0, 2 * $0) })
    func date(_ seconds: Double) -> ClockTime { ClockTime(nanoseconds: Int64(seconds * 1e9)) }
    let dates = try #require(self.series([1.0, 3, 2].map(date)))
    #expect(dates.value(at: SourceTime(nanoseconds: moment)) == value.map(date))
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

  /// `longPausesHaveNoValue(pause:isMissing:)` fails if a value is invented for a time without
  /// readings, or if a few lost readings already leave a hole.
  ///
  /// There is one reading every second, except for one pause.
  ///
  /// - Parameters:
  ///   - pause: `Double`. The length of the pause in seconds.
  ///   - isMissing: `Bool`. `true` if there is no value during the pause.
  /// - Throws: An error if the series is refused.
  @Test(arguments: [(2, false), (5, false), (5.001, true), (3600, true)])
  func longPausesHaveNoValue(pause: Double, isMissing: Bool) throws {
    let intervals = Array(repeating: 1, count: 20) + [pause] + Array(repeating: 1, count: 20)
    let series = try #require(speeds(intervals: intervals.map { Int64($0 * 1e9) }))
    let before = series.times.moments[20]
    let during = before.advanced(by: .seconds(pause / 2))
    #expect((series.value(at: during) == nil) == isMissing)
    #expect(series.value(at: before) == 20)
    #expect(series.value(at: series.times.moments[21]) == 21)
    #expect(series.reading(at: during) == 20)
  }

  /// `everyRecordingHasItsOwnLimit(seed:)` fails if a watch that records irregularly seems to lose
  /// its signal, or if the limit is calculated wrongly for any other recording.
  ///
  /// A gap is more than five times as long as nine of ten intervals. The test finds that interval
  /// by putting all of them in order.
  ///
  /// - Parameter seed: `UInt64`. Decides the number of readings and how irregular they are.
  /// - Throws: An error if the series is refused.
  @Test(arguments: 1...60)
  func everyRecordingHasItsOwnLimit(seed: UInt64) throws {
    var generator = SeededGenerator(seed: seed)
    let longest = Int64(1) << Int64.random(in: 1...50, using: &generator)
    let intervals = (0..<Int.random(in: 1...300, using: &generator)).map { index in
      Int64.random(in: 2...(index.isMultiple(of: 11) ? longest * 20 : longest), using: &generator)
    }
    let usual = intervals.sorted()[Int((Double(intervals.count) * 0.9).rounded(.up)) - 1]
    let series = try #require(speeds(intervals: intervals))
    let wrong = zip(series.times.moments, intervals).filter { moment, interval in
      let middle = moment.advanced(by: .nanoseconds(interval / 2))
      return (series.value(at: middle) == nil) != (interval > usual * 5)
    }
    #expect(wrong.map(\.1).isEmpty)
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

  /// `speeds(intervals:)` makes a series that counts 0, 1, 2 and so on.
  ///
  /// - Parameter intervals: `[Int64]`. The time between the readings in nanoseconds.
  /// - Returns: `SampleSeries<Double>?`. `nil` if an interval is not positive.
  private func speeds(intervals: [Int64]) -> SampleSeries<Double>? {
    let moments = intervals.reduce(into: [SourceTime(nanoseconds: 0)]) { moments, interval in
      moments.append(SourceTime(nanoseconds: moments[moments.count - 1].nanoseconds + interval))
    }
    return SampleTimes(moments).flatMap {
      SampleSeries(times: $0, values: moments.indices.map(Double.init))
    }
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
