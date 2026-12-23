// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import OverlayFoundation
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
}
