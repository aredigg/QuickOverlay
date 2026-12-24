// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import OverlayFoundation
import TestSupport
import Testing

extension SpeedTests {
  /// `Calculation` guards what is calculated for each frame, or for a whole recording.
  @Suite struct Calculation {
    /// `values` holds random numbers.
    ///
    /// `[Double]`. One for each reading of a long recording.
    private let values: [Double]

    /// `init()` chooses the numbers.
    init() {
      var generator = SeededGenerator(seed: 7)
      values = (0..<LongRecording.count).map { _ in .random(in: -100...100, using: &generator) }
    }

    /// `envelopeIsWorthItsPlace()` fails if a chart is drawn nearly as fast by reading all values.
    @Test func envelopeIsWorthItsPlace() async throws {
      let times = try #require(SampleTimes(LongRecording.steady.moments))
      let envelope = Envelope(try #require(SampleSeries(times: times, values: values)))
      let columns = (0..<2_000).map { $0 * 500..<($0 + 1) * 500 }
      await SpeedGain(name: "Envelope against reading all values", factor: 2).check {
        columns.map {
          envelope.range(in: times.moments[$0.lowerBound]...times.moments[$0.upperBound - 1])
        }
      } simple: {
        columns.map { column in
          var lowest = Double.infinity
          var highest = -Double.infinity
          for value in values[column] {
            lowest = min(lowest, value)
            highest = max(highest, value)
          }
          return lowest...highest
        }
      }
    }

    /// `medianIsWorthItsPlace()` fails if sorting is nearly as fast as the median of
    /// `Distribution`.
    @Test func medianIsWorthItsPlace() async throws {
      let distribution = try #require(Distribution(values))
      let middle = values.count / 2
      await SpeedGain(name: "Median against sorting", factor: 4).check {
        distribution.median
      } simple: {
        let sorted = values.sorted()
        return sorted[middle - 1].value(towards: sorted[middle], at: 0.5)
      }
    }

    /// `stepsAreMeasured()` fails if the length of a long route takes noticeable time.
    @Test func stepsAreMeasured() async throws {
      let route = LongRecording.route
      let goal = SpeedGoal(name: "Measuring one step of a route", limit: .nanoseconds(50))
      let length = await goal.check(pieces: route.count - 1) {
        zip(route, route.dropFirst()).reduce(0) { $0 + Geodesic(from: $1.0, to: $1.1).distance }
      }
      let direct = Geodesic(from: try #require(route.first), to: try #require(route.last)).distance
      #expect(abs(length - direct) < 0.01)
    }

    /// `numbersAreWritten()` fails if the texts of all items take a noticeable part of a frame.
    @Test func numbersAreWritten() async {
      let formatter = ValueFormatter(
        unit: .meters, decimals: 1, locale: Locale(identifier: "nb_NO"))
      let goal = SpeedGoal(name: "Writing a number", limit: .microseconds(3))
      let characters = await goal.check(pieces: 9_000) {
        (1_000..<10_000).reduce(0) { $0 + (formatter.text(for: Double($1) / 10)?.count ?? 0) }
      }
      #expect(characters == 9_000 * "999,9".count)
    }
  }
}
