// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import OverlayFoundation
import TestSupport
import Testing

/// `CoordinateTests` guards that only real places are accepted.
@Suite struct CoordinateTests {
  /// `longitudesAreWrittenInOneWay(given:stored:)` fails if the same place can have two values,
  /// or if a correct longitude is changed.
  ///
  /// - Parameters:
  ///   - given: `Double`. The longitude in a file. Some files count from 0 to 360.
  ///   - stored: `Double`. The same longitude from -180 to 180, as GPX demands.
  @Test(arguments: [
    (10.123456789012345, 10.123456789012345), (-180, -180), (180, -180), (359.5, -0.5),
    (-190, 170), (360, 0),
  ])
  func longitudesAreWrittenInOneWay(given: Double, stored: Double) {
    #expect(Coordinate(latitude: 0, longitude: given)?.longitude == stored)
  }

  /// `impossiblePlacesAreRefused(latitude:longitude:)` fails if damaged data can become a place.
  ///
  /// - Parameters:
  ///   - latitude: `Double`. In degrees.
  ///   - longitude: `Double`. In degrees.
  @Test(
    arguments: [
      (90.000001, 0), (-91, 0), (.nan, 0), (0, .nan), (0, .infinity), (0, 360.5), (0, -361),
    ] as [(Double, Double)])
  func impossiblePlacesAreRefused(latitude: Double, longitude: Double) {
    #expect(Coordinate(latitude: latitude, longitude: longitude) == nil)
  }

  /// `placesBetweenPointsLieOnTheShortestWay()` fails if a dot on a map leaves the route between
  /// two GPS points, or moves unevenly.
  ///
  /// - Throws: An error if a place is refused.
  @Test func placesBetweenPointsLieOnTheShortestWay() throws {
    var generator = SeededGenerator(seed: 4)
    var errors: [Double] = []
    for _ in 0..<2000 {
      let latitude = Double.random(in: -89.9...89.9, using: &generator)
      let longitude = Double.random(in: -180...180, using: &generator)
      let start = try #require(Coordinate(latitude: latitude, longitude: longitude))
      let end = try #require(
        Coordinate(
          latitude: latitude + .random(in: -0.001...0.001, using: &generator),
          longitude: longitude + .random(in: -0.001...0.001, using: &generator)))
      let fraction = Double.random(in: 0...1, using: &generator)
      let place = start.value(towards: end, at: fraction)
      let whole = Geodesic(from: start, to: end).distance
      errors.append(abs(Geodesic(from: start, to: place).distance - whole * fraction))
      errors.append(abs(Geodesic(from: place, to: end).distance - whole * (1 - fraction)))
    }
    #expect(errors.allSatisfy { $0 < 0.0001 })
  }

  /// `waysCrossTheDateLineAndThePoles(from:to:between:)` fails if a dot on a map runs around the
  /// whole Earth where the numbers jump.
  ///
  /// - Parameters:
  ///   - from: `(Double, Double)`. Latitude and longitude of the first point in degrees.
  ///   - to: `(Double, Double)`. Latitude and longitude of the next point in degrees.
  ///   - between: `(Double, Double)`. The place one quarter of the way from the first to the next.
  /// - Throws: An error if a place is refused.
  @Test(arguments: [
    ((0, 179.998), (0, -179.998), (0, 179.999)), ((0, -179.996), (0, 179.988), (0, 180)),
    ((10, 180), (10.004, 180), (10.001, 180)),
    ((89.998, 20), (89.998, -160), (89.999, 20)), ((-89.999, 20), (-89.997, -160), (-90, 0)),
  ])
  func waysCrossTheDateLineAndThePoles(
    from: (Double, Double), to: (Double, Double), between: (Double, Double)
  ) throws {
    let start = try #require(Coordinate(latitude: from.0, longitude: from.1))
    let end = try #require(Coordinate(latitude: to.0, longitude: to.1))
    let expected = try #require(Coordinate(latitude: between.0, longitude: between.1))
    let found = start.value(towards: end, at: 0.25)
    #expect(Geodesic(from: found, to: expected).distance < 0.0001)
    #expect((-180..<180).contains(found.longitude) && (-90...90).contains(found.latitude))
  }
}
