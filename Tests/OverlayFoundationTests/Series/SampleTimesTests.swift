// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import OverlayFoundation
import TestSupport
import Testing

/// `SampleTimesTests` guards the search that every shown value starts with.
@Suite struct SampleTimesTests {
  /// `Rhythm` is a way in which devices record.
  ///
  /// ## Purpose
  ///
  /// The search divides the recording into parts of equal length. Each case fills them differently.
  enum Rhythm: CaseIterable {
    /// `even` is a sensor that is read 200 times a second, with small deviations.
    case even

    /// `irregular` is a watch that saves power and records after 1 to 5 seconds.
    case irregular

    /// `paused` is a sensor that was switched off for up to three hours, several times.
    case paused

    /// `crowded` has most readings within one part, and long parts without any.
    case crowded

    /// `dense` has no free nanosecond between two readings.
    case dense

    /// `extreme` is a damaged file that uses the first and last possible moments.
    case extreme

    /// `single` has only one reading.
    case single

    /// `moments` is a recording with this rhythm.
    ///
    /// `[SourceTime]`. In order, and the same every time.
    var moments: [SourceTime] {
      var generator = SeededGenerator(seed: 5)
      let second = 1_000_000_000 as Int64
      let steps: [Int64] =
        switch self {
        case .even: (0..<5000).map { _ in .random(in: 4_950_000...5_050_000, using: &generator) }
        case .irregular: (0..<5000).map { _ in .random(in: 1...5, using: &generator) * second }
        case .paused:
          (0..<5000).map { index in
            index.isMultiple(of: 700)
              ? .random(in: 60...10_000, using: &generator) * second : 5_000_000
          }
        case .crowded: (0..<5000).map { $0 < 4500 ? 1000 : 100 * second }
        case .dense: Array(repeating: 1, count: 5000)
        case .extreme:
          [.min] + Array(repeating: 1, count: 10) + [.max, .max - 19]
            + Array(repeating: 1, count: 10)
        case .single: [-7]
        }
      return steps.reduce(into: []) { moments, step in
        moments.append(SourceTime(nanoseconds: (moments.last?.nanoseconds ?? 0) + step))
      }
    }
  }

  /// `everyMomentFindsTheReadingBeforeIt(rhythm:)` fails if the value of a wrong reading can be
  /// shown.
  ///
  /// The first and the last nanosecond of each reading are tried, because errors hide there.
  ///
  /// - Parameter rhythm: `Rhythm`. How the readings are spread.
  /// - Throws: An error if the times are refused.
  @Test(arguments: Rhythm.allCases)
  func everyMomentFindsTheReadingBeforeIt(rhythm: Rhythm) throws {
    let moments = rhythm.moments
    let times = try #require(SampleTimes(moments))
    let ends = moments.dropFirst().map { $0.nanoseconds - 1 } + [.max]
    let wrong = zip(moments, ends).enumerated().filter { index, reading in
      let end = SourceTime(nanoseconds: reading.1)
      return times.index(at: reading.0) != index || times.index(at: end) != index
    }
    #expect(wrong.map(\.offset).isEmpty)
  }

  /// `beforeTheFirstReadingThereIsNone(moments:)` fails if a value is shown before the recording
  /// has started.
  ///
  /// - Parameter moments: `[Int64]`. The readings in nanoseconds.
  @Test(arguments: [[], [5], [5, 10, 15]])
  func beforeTheFirstReadingThereIsNone(moments: [Int64]) {
    let times = SampleTimes(moments.map { SourceTime(nanoseconds: $0) })
    #expect(times != nil)
    #expect(times?.index(at: SourceTime(nanoseconds: 4)) == nil)
  }

  /// `readingsOutOfOrderAreRefused(moments:)` fails if the search can get times that it does not
  /// work for.
  ///
  /// - Parameter moments: `[Int64]`. The readings in nanoseconds.
  @Test(arguments: [[2, 1], [1, 1], [1, 2, 3, 3], [1, 2, 4, 3, 5]])
  func readingsOutOfOrderAreRefused(moments: [Int64]) {
    #expect(SampleTimes(moments.map { SourceTime(nanoseconds: $0) }) == nil)
  }
}
