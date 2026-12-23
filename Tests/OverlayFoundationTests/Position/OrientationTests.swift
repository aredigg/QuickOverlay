// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import OverlayFoundation
import Testing
import simd

/// `OrientationTests` guards the horizon line and everything else that follows the camera.
@Suite struct OrientationTests {
  /// `turnsAreEvenAndShort(start:end:fraction:between:)` fails if a horizon line turns the long way
  /// round, or faster in the middle than at the ends.
  ///
  /// Two opposite sets of numbers describe the same orientation. The negative angles below become
  /// the opposite set, so the turn must be the same as without the sign.
  ///
  /// - Parameters:
  ///   - start: `Double`. The first angle around one axis, in degrees.
  ///   - end: `Double`. The next angle around the same axis, in degrees. Written with the opposite
  ///     numbers if it is negative.
  ///   - fraction: `Double`. How far from the first to the next one.
  ///   - between: `Double`. The angle there in degrees.
  /// - Throws: An error if an orientation is refused.
  @Test(arguments: [
    (0, 90, 0.25, 22.5), (0, 90, 0.5, 45), (10, -50, 0.25, 20), (20, 170, 0.1, 35),
    (70, -70, 0.3, 70),
  ])
  func turnsAreEvenAndShort(start: Double, end: Double, fraction: Double, between: Double) throws {
    let axis = simd_normalize(SIMD3<Double>(1, -2, 3))
    let numbers = simd_quatd(angle: abs(end) * .pi / 180, axis: axis)
    let first = try #require(Orientation(simd_quatd(angle: start * .pi / 180, axis: axis)))
    let next = try #require(Orientation(end < 0 ? -numbers : numbers))
    let found = first.value(towards: next, at: fraction).rotation
    let expected = simd_quatd(angle: between * .pi / 180, axis: axis)
    #expect(simd_length((found.inverse * expected).imag) < 1e-12)
  }

  /// `everyOrientationIsAPureTurn()` fails if rounded numbers from a file can stretch a picture.
  ///
  /// - Throws: An error if the orientation is refused.
  @Test func everyOrientationIsAPureTurn() throws {
    let rounded = simd_quatd(ix: 0.1, iy: 0.7, iz: -0.3, r: 0.6)
    let orientation = try #require(Orientation(rounded))
    #expect(abs(simd_length(orientation.rotation) - 1) < 1e-15)
    #expect(simd_length((orientation.rotation.inverse * rounded).imag) < 1e-15)
  }

  /// `numbersWithoutATurnAreRefused(real:)` fails if damaged data can become an orientation.
  ///
  /// - Parameter real: `Double`. The only number that is not zero.
  @Test(arguments: [0, .nan, .infinity] as [Double])
  func numbersWithoutATurnAreRefused(real: Double) {
    #expect(Orientation(simd_quatd(ix: 0, iy: 0, iz: 0, r: real)) == nil)
  }
}
