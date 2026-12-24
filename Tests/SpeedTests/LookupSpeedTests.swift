// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import OverlayFoundation
import TestSupport
import Testing

extension SpeedTests {
  /// `Lookup` guards that values can be found in long recordings while a video plays.
  @Suite struct Lookup {
    /// `places` tells which readings to look for.
    ///
    /// `[Int]`. One million of them in no order. That is the hardest case, because the processor
    /// has none of them in its fast memory. The last reading is left out, because there is no value
    /// after it.
    private let places: [Int]

    /// `init()` chooses the readings.
    init() {
      var generator = SeededGenerator(seed: 6)
      places = (0..<LongRecording.count).map { _ in
        .random(in: 0..<LongRecording.count - 1, using: &generator)
      }
    }

    /// `questions(about:)` turns the places into moments to look for.
    ///
    /// - Parameter times: `SampleTimes`. The times of the readings.
    /// - Returns: `[SourceTime]`. One nanosecond after each chosen reading.
    private func questions(about times: SampleTimes) -> [SourceTime] {
      places.map { SourceTime(nanoseconds: times.moments[$0].nanoseconds + 1) }
    }

    /// `readingsAreFound(in:)` fails if items must wait for their values.
    ///
    /// - Parameter recording: `LongRecording`. The recording to look in.
    /// - Throws: An error if the recording is refused.
    @Test(arguments: LongRecording.allCases)
    func readingsAreFound(in recording: LongRecording) async throws {
      let times = try #require(SampleTimes(recording.moments))
      let questions = questions(about: times)
      let goal = SpeedGoal(name: "Finding a reading, \(recording)", limit: .nanoseconds(100))
      let sum = await goal.check(pieces: questions.count) {
        questions.reduce(0) { $0 + (times.index(at: $1) ?? 0) }
      }
      #expect(sum == places.reduce(0, +))
    }

    /// `tableIsWorthItsPlace()` fails if a simple search is nearly as fast as the table of
    /// `SampleTimes`.
    @Test func tableIsWorthItsPlace() async throws {
      let times = try #require(SampleTimes(LongRecording.steady.moments))
      let questions = questions(about: times)
      await SpeedGain(name: "Table against a simple search", factor: 4).check {
        questions.reduce(0) { $0 + (times.index(at: $1) ?? 0) }
      } simple: {
        questions.reduce(0) { sum, question in
          var places = 0..<times.moments.count
          while !places.isEmpty {
            let middle = places.lowerBound + places.count / 2
            places =
              times.moments[middle] <= question
              ? middle + 1..<places.upperBound : places.lowerBound..<middle
          }
          return sum + places.lowerBound - 1
        }
      }
    }

    /// `recordingsArePrepared()` fails if the table makes the opening of a recording noticeably
    /// slower.
    @Test func recordingsArePrepared() async {
      let moments = LongRecording.steady.moments
      let goal = SpeedGoal(name: "Preparing one million times", limit: .milliseconds(20))
      let count = await goal.check(pieces: 1) { SampleTimes(moments)?.moments.count }
      #expect(count == LongRecording.count)
    }

    /// `numbersAreCalculated()` fails if items must wait for a number between two readings.
    @Test func numbersAreCalculated() async throws {
      let times = try #require(SampleTimes(LongRecording.steady.moments))
      let values = (0..<LongRecording.count).map(Double.init)
      let series = try #require(SampleSeries(times: times, values: values))
      let questions = questions(about: times)
      let goal = SpeedGoal(name: "Calculating a number", limit: .nanoseconds(100))
      let sum = await goal.check(pieces: questions.count) {
        questions.reduce(0) { $0 + (series.value(at: $1) ?? 0) }
      }
      #expect(abs(sum - Double(places.reduce(0, +))) < 1)
    }

    /// `coordinatesAreCalculated()` fails if a map must wait for a position between two readings.
    @Test func coordinatesAreCalculated() async throws {
      let times = try #require(SampleTimes(LongRecording.steady.moments))
      let route = LongRecording.route
      let series = try #require(SampleSeries(times: times, values: route))
      let questions = questions(about: times)
      let goal = SpeedGoal(name: "Calculating a position", limit: .nanoseconds(200))
      let sum = await goal.check(pieces: questions.count) {
        questions.reduce(0) { $0 + (series.value(at: $1)?.latitude ?? 0) }
      }
      #expect(abs(sum - places.reduce(0) { $0 + route[$1].latitude }) < 0.01)
    }
  }
}
