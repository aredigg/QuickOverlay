// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

/// `Ellipsoid` is the shape of the Earth in WGS 84.
///
/// ## Purpose
///
/// Keeps the two numbers that define the shape, and those that follow from them, in one place.
enum Ellipsoid {
  /// `equatorialRadius` is the distance from the center to the equator.
  ///
  /// `Double`. In meters. Exact by definition.
  static var equatorialRadius: Double { 6_378_137 }

  /// `flattening` is how much shorter the way to a pole is, as a part of the way to the equator.
  ///
  /// `Double`. Exact by definition.
  static var flattening: Double { 1 / 298.257223563 }

  /// `polarRadius` is the distance from the center to a pole.
  ///
  /// `Double`. In meters.
  static var polarRadius: Double { equatorialRadius * (1 - flattening) }

  /// `polarCurvature` is the radius of the circle that fits the surface at a pole.
  ///
  /// `Double`. In meters.
  static var polarCurvature: Double { equatorialRadius / (1 - flattening) }

  /// `squaredEccentricity` is the square of the second eccentricity, another measure of the
  /// flattening.
  ///
  /// `Double`. The difference between the squares of both radii, divided by the smaller square.
  static var squaredEccentricity: Double {
    flattening * (2 - flattening) / ((1 - flattening) * (1 - flattening))
  }

  /// `thirdFlattening` is the difference between both radii divided by their sum.
  ///
  /// `Double`. Makes rows of terms shrink quickly.
  static var thirdFlattening: Double { flattening / (2 - flattening) }
}
