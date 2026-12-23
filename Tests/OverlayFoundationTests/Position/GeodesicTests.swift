// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import OverlayFoundation
import Testing

/// `GeodesicTests` guards every distance and direction that the app shows.
@Suite struct GeodesicTests {
  /// `Line` is a way with known length and direction.
  ///
  /// ## Purpose
  ///
  /// Holds the answer key: 182 unchanged lines from C. F. F. Karney, Test set for geodesics, 2010,
  /// doi 10.5281/zenodo.32156, which is in the public domain. There are 20 of each of its nine
  /// kinds, spread evenly by length, and two that a search without limits does not find.
  struct Line {
    /// `numbers` holds the columns of the file.
    ///
    /// `[Double]`. Latitude, longitude and course at the start, the same three at the end, the
    /// distance in meters, one that is not used here, how far the end moves sideways when the course
    /// is turned by one radian, and another one that is not used here.
    let numbers: [Double]

    /// `all()` reads the file.
    ///
    /// - Returns: `[Line]`. In the order of the file.
    /// - Throws: An error if the file is missing.
    static func all() throws -> [Line] {
      let file = try #require(Bundle.module.url(forResource: "GeodesicLines", withExtension: "txt"))
      return try String(contentsOf: file, encoding: .utf8).split(separator: "\n").map { row in
        Line(numbers: row.split(separator: " ").compactMap { Double($0) })
      }
    }

    /// `errors(isBackward:north:east:)` compares the app with the answer key.
    ///
    /// The way starts close to the date line, so nearly all ways to the east cross it.
    ///
    /// - Parameters:
    ///   - isBackward: `Bool`. `true` to go from the end to the start.
    ///   - north: `Double`. 1, or -1 to exchange north and south.
    ///   - east: `Double`. 1, or -1 to exchange east and west.
    /// - Returns: `(Double, Double)`. How far the distance is wrong, and how far beside the goal the
    ///   course leads, both in meters. Not a number if there is no answer.
    func errors(isBackward: Bool, north: Double, east: Double) -> (Double, Double) {
      let start = Coordinate(latitude: numbers[0] * north, longitude: 179 * east)
      let end = Coordinate(latitude: numbers[3] * north, longitude: (179 + numbers[4]) * east)
      guard let start, let end else { return (.nan, .nan) }
      let way = isBackward ? Geodesic(from: end, to: start) : Geodesic(from: start, to: end)
      let known = numbers[isBackward ? 5 : 2] * .pi / 180
      let sign = isBackward ? -1.0 : 1.0
      let expected = atan2(sin(known) * east * sign, cos(known) * north * sign)
      let turn = remainder((way.course ?? .nan) - expected, 2 * .pi)
      return (abs(way.distance - numbers[6]), abs(turn * numbers[8]))
    }
  }

  /// `officialLinesAreMatched(isBackward:north:east:)` fails if a distance is wrong by a tenth of a
  /// micrometer, or if a course points to the wrong side.
  ///
  /// - Parameters:
  ///   - isBackward: `Bool`. `true` to go from the end to the start.
  ///   - north: `Double`. 1, or -1 to exchange north and south.
  ///   - east: `Double`. 1, or -1 to exchange east and west.
  /// - Throws: An error if the answer key is missing.
  @Test(arguments: [
    (false, 1, 1), (false, 1, -1), (false, -1, 1), (false, -1, -1), (true, 1, 1), (true, 1, -1),
    (true, -1, 1), (true, -1, -1),
  ])
  func officialLinesAreMatched(isBackward: Bool, north: Double, east: Double) throws {
    let lines = try Line.all()
    let wrong = lines.filter { line in
      let (distance, sideways) = line.errors(isBackward: isBackward, north: north, east: east)
      return !(distance <= 1e-7 && sideways <= 1e-7)
    }
    #expect(lines.count == 182)
    #expect(wrong.map(\.numbers).isEmpty)
  }

  /// `publishedExamplesAreMatched(from:to:course:distance:)` fails if the calculation differs from
  /// the paper that describes it.
  ///
  /// The examples are tables 2, 3 and 6 in C. F. F. Karney, Algorithms for geodesics, Journal of
  /// Geodesy 87, 2013. They have fewer decimals than the official lines.
  ///
  /// - Parameters:
  ///   - from: `(Double, Double)`. Latitude and longitude of the start in degrees.
  ///   - to: `(Double, Double)`. Latitude and longitude of the end in degrees.
  ///   - course: `Double`. The direction at the start in degrees.
  ///   - distance: `Double`. The distance in meters.
  @Test(arguments: [
    ((40, 0), (41.79331020506, 137.84490004377), 30, 10_000_000),
    ((-30.12345, 0), (-30.12344, 0.00005), 77.04353354237, 4.944208),
    ((-30, 0), (29.9, 179.8), 161.89052473633, 19_989_832.827610),
  ])
  func publishedExamplesAreMatched(
    from: (Double, Double), to: (Double, Double), course: Double, distance: Double
  ) {
    let way = geodesic(from: from, to: to)
    #expect(abs((way?.distance ?? .nan) - distance) < 2e-6)
    #expect(abs((way?.course ?? .nan) * 180 / .pi - course) < 1e-8)
  }

  /// `nearbyPlacesAreMatched(start:end:longitude:course:distance:)` fails if the formula for steps
  /// between GPS points is wrong by a tenth of a micrometer, or if it is used for too long ways.
  ///
  /// The official lines have hardly any ways of this length. These values are calculated with
  /// GeographicLib 2.2, the reference code by the same author. The last two are too long.
  ///
  /// - Parameters:
  ///   - start: `Double`. The latitude of the start in degrees.
  ///   - end: `Double`. The latitude of the end in degrees.
  ///   - longitude: `Double`. How far east the end is, in degrees.
  ///   - course: `Double`. The direction at the start in degrees.
  ///   - distance: `Double`. The distance in meters.
  @Test(arguments: [
    (-75, -74.86, 0.145, 15.147937068549, 16183.61987326),
    (-33.9, -33.76, 0.14, 39.885891483983, 20226.00102210),
    (0.05, -0.09, -0.149, 226.975726744083, 22688.27916577),
    (22.5, 22.64, 0.149, 44.637791916525, 21798.44598276),
    (45, 45.149, 0.149, 35.267144224045, 20294.26505507),
    (59.9, 59.76, -0.149, 208.246197570900, 17694.97900859),
    (85, 84.86, 0.149, 174.552422954768, 15704.92311992),
    (60, 60.3, 0.3, 26.369080192282, 37348.10891427),
    (-40, -40.3, 0.3, 142.595121623247, 41988.70036249),
  ])
  func nearbyPlacesAreMatched(
    start: Double, end: Double, longitude: Double, course: Double, distance: Double
  ) {
    let way = geodesic(from: (start, 0), to: (end, longitude))
    #expect(abs((way?.distance ?? .nan) - distance) < 1e-7)
    #expect(abs((way?.course ?? .nan) - course * .pi / 180) * distance < 1e-7)
  }

  /// `specialWaysHaveTheirKnownLength(from:to:distance:)` fails if the calculation breaks down at a
  /// pole, along the equator, on the opposite side of the Earth or at the date line.
  ///
  /// The last way is an official line that ends one nanometer further away. Rounding errors lead to
  /// the root of a negative number there, if nothing prevents it.
  ///
  /// - Parameters:
  ///   - from: `(Double, Double)`. Latitude and longitude of the start in degrees.
  ///   - to: `(Double, Double)`. Latitude and longitude of the end in degrees.
  ///   - distance: `Double`. In meters. Along the equator from its radius of 6,378,137 meters. Half
  ///     of a full meridian is 20,003,931.4586254 meters in the description of the official test set.
  @Test(arguments: [
    ((90, 0), (-90, 0), 20_003_931.4586254), ((90, 20), (-90, -130), 20_003_931.4586254),
    ((0, 0), (0, 180), 20_003_931.4586254), ((0, 25), (90, 0), 10_001_965.7293127),
    ((0, 0), (0, 90), 10_018_754.1713946), ((0, 179.99), (0, -179.99), 2_226.3898159),
    ((60, 10), (60, 10), 0), ((90, 10), (90, -80), 0),
    ((35.247002722719, 0), (-35.24700272271901, 179.5067208853915), 19_981_477.7591818862),
  ])
  func specialWaysHaveTheirKnownLength(
    from: (Double, Double), to: (Double, Double), distance: Double
  ) {
    #expect(abs((geodesic(from: from, to: to)?.distance ?? .nan) - distance) < 1e-7)
  }

  /// `everyPairOfSpecialPlacesHasAnAnswer()` fails if a division by zero can reach the screen.
  @Test func everyPairOfSpecialPlacesHasAnAnswer() {
    let latitudes = [-90, -89.999999, -45, -1e-20, 0, 1e-300, 1e-9, 45, 90]
    let longitudes = [-180, -90, -1e-20, 0, 1e-9, 90, 179.4, 179.999999]
    let places = latitudes.flatMap { latitude in longitudes.map { (latitude, $0) } }
    let wrong = places.flatMap { from in places.map { (from, $0) } }.filter { from, to in
      guard let way = geodesic(from: from, to: to) else { return true }
      let isPossible = (0...20_003_931.4586255).contains(way.distance)
      let isDirection = way.course.map { (0..<2 * .pi).contains($0) } ?? (way.distance == 0)
      return !isPossible || !isDirection
    }
    #expect(wrong.isEmpty)
  }

  /// `coursesCountClockwiseFromNorth(latitude:longitude:course:)` fails if a compass would point the
  /// wrong way.
  ///
  /// - Parameters:
  ///   - latitude: `Double`. Where the way from the equator ends, in degrees.
  ///   - longitude: `Double`. Where the way from the equator ends, in degrees.
  ///   - course: `Double?`. The direction in degrees. `nil` if the way has no length.
  @Test(
    arguments: [(1, 0, 0), (0, 1, 90), (-1, 0, 180), (0, -1, 270), (0, 0, nil)]
      as [(Double, Double, Double?)])
  func coursesCountClockwiseFromNorth(latitude: Double, longitude: Double, course: Double?) {
    let way = geodesic(from: (0, 0), to: (latitude, longitude))
    #expect(way?.course == course.map { $0 * .pi / 180 })
  }

  /// `geodesic(from:to:)` finds the shortest way between two places.
  ///
  /// - Parameters:
  ///   - from: `(Double, Double)`. Latitude and longitude of the start in degrees.
  ///   - to: `(Double, Double)`. Latitude and longitude of the end in degrees.
  /// - Returns: `Geodesic?`. `nil` if one of the places does not exist.
  private func geodesic(from: (Double, Double), to: (Double, Double)) -> Geodesic? {
    guard let start = Coordinate(latitude: from.0, longitude: from.1),
      let end = Coordinate(latitude: to.0, longitude: to.1)
    else { return nil }
    return Geodesic(from: start, to: end)
  }
}
