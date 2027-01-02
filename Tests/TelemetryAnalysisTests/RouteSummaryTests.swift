// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import OverlayFoundation
import Telemetry
import Testing

@testable import TelemetryAnalysis

/// `RouteSummaryTests` guards the numbers that the user reads about a ride.
@Suite struct RouteSummaryTests {
  /// `calm` is a ride with a long stop in the middle.
  ///
  /// `InventedRide`. 3 km, and 15 minutes long.
  private let calm = InventedRide(
    speeds: [Double](repeating: 5, count: 300) + [Double](repeating: 0, count: 300)
      + [Double](repeating: 5, count: 300))

  /// `summary(of:)` calculates the numbers.
  ///
  /// - Parameter ride: `InventedRide`. What was recorded.
  /// - Returns: `RouteSummary`. The numbers.
  /// - Throws: `any Error`. If there is no summary.
  private func summary(of ride: InventedRide) throws -> RouteSummary {
    try #require(RouteSummary(of: ride.measured, lasting: .seconds(ride.speeds.count)))
  }

  /// `theDistanceIsRight()` fails if the trembling of the receiver makes a way longer, above all
  /// during a stop, or if the speed is calculated without this stop.
  ///
  /// - Throws: `any Error`. If there is no summary.
  @Test func theDistanceIsRight() throws {
    let summary = try summary(of: calm)
    let distance = try #require(summary.distance)
    #expect(abs(distance / calm.length - 1) < 0.02, "\(distance)")
    let speed = try #require(summary.averageSpeed)
    #expect(abs(speed - distance / 899.9) < 0.001)
  }

  /// `mistakesDoNotCount(jump:)` fails if a position that is far away makes a way longer, if
  /// only the speed gives it away, or if only the receiver itself says that it is bad.
  ///
  /// - Parameter jump: `Range<Int>`. Which readings are 400 m away.
  /// - Throws: `any Error`. If there is no summary.
  @Test(arguments: [1000..<1001, 1000..<1040, 4000..<4001]) func mistakesDoNotCount(
    jump: Range<Int>
  ) throws {
    for dilution in [1.5, 20] {
      var ride = calm
      for reading in jump { (ride.mistakes[reading], ride.dilutions[reading]) = (400, dilution) }
      var measured = ride.measured
      if dilution == 20 { measured[.groundSpeed] = nil }
      let summary = try #require(RouteSummary(of: measured, lasting: .seconds(900)))
      let distance = try #require(summary.distance)
      #expect(abs(distance / calm.length - 1) < 0.03, "\(dilution): \(distance)")
    }
  }

  /// `aGapIsBridged()` fails if a way gets shorter because the receiver has lost its satellites for
  /// a while, for example in a tunnel.
  ///
  /// - Throws: `any Error`. If there is no summary.
  @Test func aGapIsBridged() throws {
    var ride = calm
    ride.missing = 1000..<2000
    let summary = try summary(of: ride)
    let distance = try #require(summary.distance)
    #expect(abs(distance / calm.length - 1) < 0.02, "\(distance)")
    #expect(summary.shareWithFix == 8.0 / 9)
  }

  /// `theLineShowsTheWay()` fails if a map has to draw far too many points, if the line leaves the
  /// way because of a mistake, if it crosses a gap, or if it does not reach both ends.
  ///
  /// - Throws: `any Error`. If there is no summary.
  @Test func theLineShowsTheWay() throws {
    var ride = InventedRide(speeds: [Double](repeating: 20, count: 2000))
    ride.missing = 5000..<6000
    for reading in 9000..<9010 { ride.mistakes[reading] = 400 }
    let line = try #require(try summary(of: ride).line)
    let (first, last) = (try #require(line.pieces.first), try #require(line.pieces.last))
    #expect(first.count + last.count > 500 && line.pieces.map(\.count).reduce(0, +) < 2100)
    let way = line.pieces.map { piece in
      piece.indices.dropFirst().reduce(0) {
        $0 + Geodesic(from: piece[$1 - 1], to: piece[$1]).distance
      }
    }
    #expect(abs(way.reduce(0, +) - 38_000) < 100, "\(way)")
    let meters = [first[0], first[first.count - 1], last[last.count - 1]]
      .map { $0.latitude * 110_574.28 }
    let ends = [0.0, 10_000, 40_000]
    #expect(zip(meters, ends).allSatisfy { abs($0 - $1) < 7 }, "\(meters)")
  }

  /// `theGradeIsHonest(dilution:missing:grade:)` fails if bad positions are praised, or if a
  /// receiver that hardly ever knew its position gets the grade of the few good moments.
  ///
  /// - Parameters:
  ///   - dilution: `Double`. How badly the satellites are placed.
  ///   - missing: `Range<Int>`. The readings without a position.
  ///   - grade: `PositionGrade`. What is expected.
  /// - Throws: `any Error`. If there is no summary.
  @Test(
    arguments: [
      (1.9, 0..<0, .excellent), (2, 0..<0, .good), (4.9, 0..<0, .good), (5, 0..<0, .usable),
      (10, 0..<0, .usable), (10.1, 0..<0, .poor), (1.9, 0..<40, .excellent), (1.9, 0..<60, .poor),
      (1.9, 0..<100, .poor),
    ] as [(Double, Range<Int>, PositionGrade)])
  func theGradeIsHonest(dilution: Double, missing: Range<Int>, grade: PositionGrade) throws {
    var ride = InventedRide(speeds: [Double](repeating: 5, count: 10))
    for reading in 0..<100 { ride.dilutions[reading] = dilution }
    ride.missing = missing
    let summary = try summary(of: ride)
    #expect(summary.grade == grade && summary.dilution == (missing.count > 50 ? nil : dilution))
    #expect((summary.distance == nil) == (missing.count == 100))
  }

  /// `theTimesAreThoseOfTheRecording()` fails if the wrong times of the first two seconds count, if
  /// the start is when the satellites were found, or if the end ignores a pause between two files.
  ///
  /// - Throws: `any Error`. If there is no summary.
  @Test func theTimesAreThoseOfTheRecording() throws {
    var ride = calm
    (ride.missing, ride.pause) = (0..<600, .seconds(3600))
    let summary = try summary(of: ride)
    #expect(
      summary.start == ClockTime(year: 2024, month: 5, day: 12, hour: 12, minute: 0, second: 0))
    #expect(
      summary.end == ClockTime(year: 2024, month: 5, day: 12, hour: 13, minute: 15, second: 0))
  }

  /// `theHighestSpeedWasMeasured()` fails if a mistake is told as the highest speed, or if the
  /// number is one that nobody has measured.
  ///
  /// - Throws: `any Error`. If there is no summary.
  @Test func theHighestSpeedWasMeasured() throws {
    var ride = calm
    (ride.speeds[100], ride.speeds[200]) = (7, 300)
    #expect(try summary(of: ride).highestSpeed == 7)
  }

  /// `withoutReceiverThereIsNothing()` fails if a camera without GPS gets a summary full of zeros.
  @Test func withoutReceiverThereIsNothing() {
    #expect(RouteSummary(of: [:], lasting: .seconds(10)) == nil)
  }
}
