// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import OverlayFoundation
import TestSupport
import Testing

/// `TimePointTests` guards the arithmetic that all matching in time depends on.
@Suite struct TimePointTests {
  /// `earlierTimesComeFirst()` fails if the order is turned round, or if a time is before itself.
  @Test func earlierTimesComeFirst() {
    let early = VideoTime(nanoseconds: -1)
    let late = VideoTime(nanoseconds: 1)
    #expect(early < late)
    #expect(!(late < early))
    #expect(!(late < late))
  }

  /// `theStepBetweenTwoTimesLeadsFromOneToTheOther()` fails if a step loses a nanosecond.
  @Test func theStepBetweenTwoTimesLeadsFromOneToTheOther() {
    var generator = SeededGenerator(seed: 2)
    let wrong = (0..<10_000).filter { _ in
      let start = VideoTime(nanoseconds: .random(in: .min ... .max, using: &generator))
      let end = VideoTime(nanoseconds: .random(in: .min ... .max, using: &generator))
      return start.advanced(by: start.duration(to: end)) != end
    }
    #expect(wrong.isEmpty)
  }

  /// `partsOfANanosecondAreRounded(seconds:nanoseconds:)` fails if steps are cut off, which makes
  /// all of them a little too short.
  ///
  /// - Parameters:
  ///   - seconds: `Int`. A third of this many seconds is added.
  ///   - nanoseconds: `Int64`. The nearest whole nanosecond.
  @Test(arguments: [(1, 333_333_333), (2, 666_666_667), (-1, -333_333_333), (-2, -666_666_667)])
  func partsOfANanosecondAreRounded(seconds: Int, nanoseconds: Int64) {
    let moved = VideoTime(nanoseconds: 0).advanced(by: .seconds(seconds) / 3)
    #expect(moved.nanoseconds == nanoseconds)
  }

  /// `stepsBeyondTheEndStopThere()` fails if a damaged file with a huge time can crash the app.
  @Test func stepsBeyondTheEndStopThere() {
    let long = Duration.seconds(Int64.max)
    #expect(VideoTime(nanoseconds: 1).advanced(by: long).nanoseconds == .max)
    #expect(VideoTime(nanoseconds: -1).advanced(by: .zero - long).nanoseconds == .min)
  }
}
