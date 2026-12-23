// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Darwin

/// `SineCosine` is an angle that is stored as its sine and its cosine.
///
/// ## Purpose
///
/// Calculations on an ellipsoid need the sine and cosine of the same angles again and again, but
/// seldom the angles. Storing both avoids slow functions, and loses no precision close to 90
/// degrees. The two may be multiplied by the same positive number, which does not change the angle.
struct SineCosine {
  /// `sine` is the sine of the angle.
  ///
  /// `Double`. From -1 to 1 after `normalized`.
  let sine: Double

  /// `cosine` is the cosine of the angle.
  ///
  /// `Double`. From -1 to 1 after `normalized`.
  let cosine: Double

  /// `init(sine:cosine:)` creates an angle from its parts.
  ///
  /// - Parameters:
  ///   - sine: `Double`. The sine, or the sine multiplied by a positive number.
  ///   - cosine: `Double`. The cosine multiplied by the same number.
  init(sine: Double, cosine: Double) {
    self.sine = sine
    self.cosine = cosine
  }

  /// `init(degrees:)` calculates both parts.
  ///
  /// They are exact for every multiple of 90 degrees.
  ///
  /// - Parameter degrees: `Double`. The angle in degrees.
  init(degrees: Double) {
    sine = __sinpi(degrees / 180)
    cosine = __cospi(degrees / 180)
  }

  /// `init(radians:)` calculates both parts.
  ///
  /// - Parameter radians: `Double`. The angle in radians.
  init(radians: Double) {
    sine = sin(radians)
    cosine = cos(radians)
  }

  /// `normalized` is the same angle with the true sine and cosine.
  ///
  /// `SineCosine`. Not a number if both parts are zero.
  var normalized: SineCosine {
    let length = (sine * sine + cosine * cosine).squareRoot()
    return SineCosine(sine: sine / length, cosine: cosine / length)
  }

  /// `radians` is the angle itself.
  ///
  /// `Double`. From -π to π.
  var radians: Double { atan2(sine, cosine) }

  /// `advanced(by:)` adds another angle.
  ///
  /// - Parameter other: `SineCosine`. The angle to add.
  /// - Returns: `SineCosine`. The sum of both angles.
  func advanced(by other: SineCosine) -> SineCosine {
    SineCosine(
      sine: sine * other.cosine + cosine * other.sine,
      cosine: cosine * other.cosine - sine * other.sine)
  }

  /// `distance(to:)` subtracts this angle from another one.
  ///
  /// - Parameter other: `SineCosine`. The angle to measure to.
  /// - Returns: `SineCosine`. The other angle minus this one.
  func distance(to other: SineCosine) -> SineCosine {
    other.advanced(by: SineCosine(sine: -sine, cosine: cosine))
  }

  /// `arc(to:)` measures the way to an angle that is known to be ahead.
  ///
  /// - Parameter other: `SineCosine`. The angle to measure to.
  /// - Returns: `SineCosine`. Between 0 and 180 degrees. Rounding errors that lead behind this
  ///   angle become 0.
  func arc(to other: SineCosine) -> SineCosine {
    let way = distance(to: other)
    return SineCosine(sine: way.sine > 0 ? way.sine : 0, cosine: way.cosine)
  }

  /// `isBefore(_:)` compares two angles.
  ///
  /// - Parameter other: `SineCosine`. An angle less than 180 degrees away.
  /// - Returns: `Bool`. `true` if the other angle is larger. `false` if one is not a number.
  func isBefore(_ other: SineCosine) -> Bool {
    distance(to: other).sine > 0
  }
}
