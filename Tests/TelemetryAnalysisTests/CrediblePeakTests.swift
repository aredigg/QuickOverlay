// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import OverlayFoundation
import TestSupport
import Testing

@testable import TelemetryAnalysis

/// `CrediblePeakTests` guards that a mistake of a satellite receiver does not spoil a scale.
@Suite struct CrediblePeakTests {
  /// `series(_:every:)` invents readings.
  ///
  /// - Parameters:
  ///   - values: `[Double]`. The readings.
  ///   - seconds: `Int64`. How much time there is between two of them.
  /// - Returns: `SampleSeries<Double>`. The first one is at zero.
  /// - Throws: `any Error`. If the readings are refused.
  private func series(_ values: [Double], every seconds: Int64 = 1) throws -> SampleSeries<Double> {
    let times = values.indices.map {
      SourceTime(nanoseconds: Int64($0) * seconds * 1_000_000_000)
    }
    let moments = try #require(SampleTimes(times))
    return try #require(SampleSeries(times: moments, values: values))
  }

  /// `aShortMistakeDoesNotCount()` fails if a scale reaches to a speed that was only claimed for a
  /// moment, or if it ends below one that was really reached.
  ///
  /// - Throws: `any Error`. If the readings are refused.
  @Test func aShortMistakeDoesNotCount() throws {
    let calm = [Double](repeating: 10, count: 20)
    let peaks: [(values: [Double], peak: Double)] = [
      (calm + [500] + calm, 15), (calm + [14] + calm, 14),
      (calm + [Double](repeating: 30, count: 10) + calm, 15),
      (calm + [Double](repeating: 30, count: 11) + calm, 30),
      ([0, 500, 500, 0], 500), ([0], 0),
    ]
    for (values, peak) in peaks {
      #expect(CrediblePeak(of: try series(values), dilution: nil).value == peak, "\(values)")
    }
  }

  /// `aGapProvesNothing()` fails if a scale reaches to a speed that was claimed just before and
  /// after the receiver had lost its satellites, as if it had been held all the time.
  ///
  /// - Throws: `any Error`. If the readings are refused.
  @Test func aGapProvesNothing() throws {
    let seconds = Array(0...20) + Array(40...60)
    let values = seconds.map { $0 == 20 || $0 == 40 ? 500.0 : 10 }
    let times = seconds.map { SourceTime(nanoseconds: Int64($0) * 1_000_000_000) }
    let moments = try #require(SampleTimes(times))
    let speeds = try #require(SampleSeries(times: moments, values: values))
    #expect(CrediblePeak(of: speeds, dilution: nil).value == 15)
  }

  /// `aBadViewOfTheSkyDoesNotCount()` fails if a scale reaches to a speed that was measured while
  /// the satellites were placed badly, or if there is no scale because this was always so.
  ///
  /// The recordings are too short to tell a mistake from the time that it lasts.
  ///
  /// - Throws: `any Error`. If the readings are refused.
  @Test func aBadViewOfTheSkyDoesNotCount() throws {
    let speeds = try series([40, 40, 10, 12, 50, 60, 11, 90])
    let peaks: [(dilutions: [Double], peak: Double)] = [
      ([9, 2, 5, 9], 60), ([9, 9, 9, 9], 90), ([1, 9, 9, 9], 40), ([9, 5, 5.1], 12), ([1, 1], 40),
    ]
    for (dilutions, peak) in peaks {
      let dilution = try series(dilutions, every: 2)
      #expect(CrediblePeak(of: speeds, dilution: dilution).value == peak, "\(dilutions)")
    }
  }

  /// `theFastWayFindsTheSame(seed:)` fails if the highest speed that was held is not found in any
  /// readings, with any pauses between them.
  ///
  /// The slow way looks at all readings for each period of ten seconds. One more reading that is
  /// much too high makes sure that only this speed counts.
  ///
  /// - Parameter seed: `UInt64`. Other readings for each number.
  /// - Throws: `any Error`. If the readings are refused.
  @Test(arguments: 0..<20 as Range<UInt64>) func theFastWayFindsTheSame(seed: UInt64) throws {
    var generator = SeededGenerator(seed: seed)
    var (times, values): ([SourceTime], [Double]) = ([], [])
    var moment: Int64 = 0
    for _ in 0..<200 {
      moment += .random(in: 1...3_000_000_000, using: &generator)
      times.append(SourceTime(nanoseconds: moment))
      values.append(.random(in: 0...40, using: &generator).rounded())
    }
    values[100] = 1e9
    let held = times.indices.compactMap { start -> Double? in
      let end = times.indices.first { times[start].duration(to: times[$0]) >= .seconds(10) }
      return end.flatMap { values[start...$0].min() }
    }
    let moments = try #require(SampleTimes(times))
    let speeds = try #require(SampleSeries(times: moments, values: values))
    let expected = try #require(held.max()) * 1.5
    #expect(CrediblePeak(of: speeds, dilution: nil).value == expected)
  }
}
