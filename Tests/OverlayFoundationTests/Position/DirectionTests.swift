// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import OverlayFoundation
import Testing

/// `DirectionTests` guards every compass and every arrow on a map.
@Suite struct DirectionTests {
  /// `anglesAreWrittenInOneWay(given:stored:)` fails if the same direction can have two values.
  ///
  /// - Parameters:
  ///   - given: `Double`. An angle in degrees.
  ///   - stored: `Double`. The same direction from 0 up to, but not including, 360 degrees.
  /// - Throws: An error if the direction is refused.
  @Test(arguments: [(90, 90), (-90, 270), (360, 0), (725, 5), (-725, 355), (-1e-20, 0)])
  func anglesAreWrittenInOneWay(given: Double, stored: Double) throws {
    let direction = try #require(Direction(radians: given * .pi / 180))
    #expect((0..<2 * .pi).contains(direction.radians))
    #expect(abs(direction.radians * 180 / .pi - stored) < 1e-12)
  }

  /// `anglesThatAreNotNumbersAreRefused(radians:)` fails if damaged data can become a direction.
  ///
  /// - Parameter radians: `Double`. Not a number, or without an end.
  @Test(arguments: [.nan, .infinity, -.infinity] as [Double])
  func anglesThatAreNotNumbersAreRefused(radians: Double) {
    #expect(Direction(radians: radians) == nil)
  }

  /// `turnsTakeTheShortWay(start:end:fraction:between:)` fails if a needle spins all the way round
  /// when the course passes north.
  ///
  /// - Parameters:
  ///   - start: `Double`. The first direction in degrees.
  ///   - end: `Double`. The next direction in degrees.
  ///   - fraction: `Double`. How far from the first to the next one.
  ///   - between: `Double`. The direction there in degrees.
  /// - Throws: An error if a direction is refused.
  @Test(arguments: [
    (10, 30, 0.25, 15), (350, 10, 0.25, 355), (350, 10, 0.75, 5), (10, 350, 0.25, 5),
    (10, 350, 0.75, 355), (10, 200, 0.5, 285), (90, 90, 0.3, 90),
  ])
  func turnsTakeTheShortWay(start: Double, end: Double, fraction: Double, between: Double) throws {
    let first = try #require(Direction(radians: start * .pi / 180))
    let next = try #require(Direction(radians: end * .pi / 180))
    let found = first.value(towards: next, at: fraction)
    #expect(abs(found.radians * 180 / .pi - between) < 1e-12)
  }
}
