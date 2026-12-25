// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

/// `ArcIntegral` turns an arc on a sphere into something on the ellipsoid.
///
/// ## Purpose
///
/// The shortest way between two places on the ellipsoid belongs to a great circle on a sphere. Its
/// length and the change of longitude along it are calculated in the same way, only with other
/// numbers.
///
/// The numbers are from C. F. F. Karney, Algorithms for geodesics, Journal of Geodesy 87, 2013, and
/// his GeographicLib (see `Notices.md`). Terms after the fourth power are left out. This changes
/// distances by less than ten nanometers.
struct ArcIntegral {
  /// `factor` multiplies the whole result.
  ///
  /// `Double`. Close to 1.
  private let factor: Double

  /// `terms` belong to the sine of two, four, six and eight times the angle.
  ///
  /// `(Double, Double, Double, Double)`. Each is much smaller than the one before.
  private let terms: (Double, Double, Double, Double)

  /// `distance(_:)` prepares the calculation of distances.
  ///
  /// - Parameter small: `Double`. The number that tells how the way crosses the ellipsoid.
  /// - Returns: `ArcIntegral`. Gives distances divided by the radius at the poles.
  static func distance(_ small: Double) -> ArcIntegral {
    let square = small * small
    return ArcIntegral(
      factor: (1 + square * (1 / 4 + square / 64)) / (1 - small),
      terms: (
        small * (-1 / 2 + square * 3 / 16),
        square * (-1 / 16 + square / 32),
        small * square * (-1 / 48),
        square * square * (-5 / 512)
      ))
  }

  /// `longitude(_:)` prepares the calculation of longitudes.
  ///
  /// - Parameter small: `Double`. The number that tells how the way crosses the ellipsoid.
  /// - Returns: `ArcIntegral`. Gives what the longitude on the sphere must be reduced by, before it
  ///   is multiplied by the flattening and the sine of the direction at the equator.
  static func longitude(_ small: Double) -> ArcIntegral {
    let third = Ellipsoid.thirdFlattening
    let square = small * small
    return ArcIntegral(
      factor: 1 - small * (1 - third) / 2 - square * (1 / 4 + third / 8 - third * third * 3 / 8)
        - small * square * (1 / 16 + third * 3 / 16) - square * square * 3 / 64,
      terms: (
        small * (1 - third) / 4 + square * (1 - third * third) / 8
          + small * square * (1 + third) * 3 / 64 + square * square * 5 / 128,
        square * (2 - third * 3 + third * third) / 32 + small * square * (3 - third * 2) / 64
          + square * square * 3 / 128,
        small * square * (5 - third * 9) / 192 + square * square * 3 / 128,
        square * square * 7 / 512
      ))
  }

  /// `value(over:from:to:)` calculates the integral along an arc.
  ///
  /// - Parameters:
  ///   - arc: `Double`. The length of the arc in radians.
  ///   - start: `SineCosine`. The angle where the arc starts, normalized.
  ///   - end: `SineCosine`. The angle where the arc ends, normalized.
  /// - Returns: `Double`. In radians.
  func value(over arc: Double, from start: SineCosine, to end: SineCosine) -> Double {
    factor * (arc + sum(at: end) - sum(at: start))
  }

  /// `sum(at:)` adds up the terms with the method of Clenshaw, which needs only one sine and
  /// cosine.
  ///
  /// - Parameter angle: `SineCosine`. Where to calculate the sum, normalized.
  /// - Returns: `Double`. The sum of the terms, each multiplied by its sine.
  private func sum(at angle: SineCosine) -> Double {
    let turn = 2 * (angle.cosine - angle.sine) * (angle.cosine + angle.sine)
    let third = turn * terms.3 + terms.2
    let second = turn * third - terms.3 + terms.1
    let first = turn * second - third + terms.0
    return 2 * angle.sine * angle.cosine * first
  }
}
