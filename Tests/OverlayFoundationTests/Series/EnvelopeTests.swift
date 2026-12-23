// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import OverlayFoundation
import TestSupport
import Testing

/// `EnvelopeTests` guards every chart, and the curves in the timeline.
@Suite struct EnvelopeTests {
  /// `everyPeriodHasItsExactLimits(count:)` fails if a short peak can disappear from a chart, or
  /// if a chart is drawn too high or too low.
  ///
  /// Random periods are compared with a search through all readings. The number of readings is
  /// chosen just below and above the size of each step, because errors hide there. One of ten
  /// readings is not a number, as in recordings with faults.
  ///
  /// - Parameter count: `Int`. The number of readings.
  /// - Throws: An error if the series is refused.
  @Test(arguments: [0, 1, 2, 15, 16, 17, 255, 256, 257, 4096, 4097, 10_000])
  func everyPeriodHasItsExactLimits(count: Int) throws {
    var generator = SeededGenerator(seed: UInt64(count))
    let values = (0..<count).map { _ in
      Int.random(in: 0..<10, using: &generator) == 0
        ? .nan : Double.random(in: -100...100, using: &generator)
    }
    let series = try #require(series(values))
    let envelope = Envelope(series)
    let wrong = (0..<50).filter { _ in
      let ends = (0..<2).map { _ in Int64.random(in: -5...Int64(count) * 10, using: &generator) }
      let period = moment(ends.min() ?? 0)...moment(ends.max() ?? 0)
      return envelope.range(in: period) != limits(of: series, in: period)
    }
    #expect(wrong.isEmpty)
  }

  /// `periodsWithoutValuesHaveNoLimits(start:end:)` fails if a chart draws something where nothing
  /// was recorded.
  ///
  /// - Parameters:
  ///   - start: `Int64`. In nanoseconds. There are readings from 0 to 190, and from 9000 to 9190.
  ///   - end: `Int64`. In nanoseconds.
  /// - Throws: An error if the series is refused.
  @Test(arguments: [(-10, -1), (9191, 9200), (191, 8999)])
  func periodsWithoutValuesHaveNoLimits(start: Int64, end: Int64) throws {
    let moments = (0..<40).map { moment($0 < 20 ? $0 * 10 : $0 * 10 + 8800) }
    let times = try #require(SampleTimes(moments))
    let series = try #require(SampleSeries(times: times, values: Array(repeating: 1.5, count: 40)))
    #expect(Envelope(series).range(in: moment(start)...moment(end)) == nil)
  }

  /// `limits(of:in:)` searches through all readings.
  ///
  /// - Parameters:
  ///   - series: `SampleSeries<Double>`. The readings.
  ///   - period: `ClosedRange<SourceTime>`. The first and the last moment to look at.
  /// - Returns: `ClosedRange<Double>?`. The lowest and highest reading in the period, or value at
  ///   its ends. `nil` if there is none.
  private func limits(
    of series: SampleSeries<Double>, in period: ClosedRange<SourceTime>
  ) -> ClosedRange<Double>? {
    let readings = zip(series.times.moments, series.values).filter { period.contains($0.0) }
    let ends = [period.lowerBound, period.upperBound].compactMap { series.value(at: $0) }
    let numbers = (readings.map(\.1) + ends).filter { !$0.isNaN }
    guard let low = numbers.min(), let high = numbers.max() else { return nil }
    return low...high
  }

  /// `series(_:)` joins values with one reading every ten nanoseconds.
  ///
  /// - Parameter values: `[Double]`. The readings.
  /// - Returns: `SampleSeries<Double>?`. Never `nil` for valid code.
  private func series(_ values: [Double]) -> SampleSeries<Double>? {
    SampleTimes(values.indices.map { moment(Int64($0) * 10) })
      .flatMap { SampleSeries(times: $0, values: values) }
  }

  /// `moment(_:)` creates a moment.
  ///
  /// - Parameter nanoseconds: `Int64`. Counted from the start of the recording.
  /// - Returns: `SourceTime`. The moment.
  private func moment(_ nanoseconds: Int64) -> SourceTime {
    SourceTime(nanoseconds: nanoseconds)
  }
}
