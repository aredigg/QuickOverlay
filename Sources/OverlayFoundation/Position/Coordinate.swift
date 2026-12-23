// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Darwin

/// `Coordinate` is a place on the surface of the Earth in WGS 84, the system that GPS uses.
///
/// ## Purpose
///
/// Every place that exists is a real one, written in only one way. Code that gets a `Coordinate`
/// never has to check it.
public struct Coordinate: Sendable, Hashable {
  /// `latitude` is how far north the place is.
  ///
  /// `Double`. In degrees, from -90 at the south pole to 90 at the north pole.
  public let latitude: Double

  /// `longitude` is how far east the place is.
  ///
  /// `Double`. In degrees, from -180 up to, but not including, 180.
  public let longitude: Double

  /// `init(latitude:longitude:)` creates a place.
  ///
  /// The result is `nil` if there is no such place. A longitude outside of the usual range is moved
  /// into it, because some files count from 0 to 360.
  ///
  /// - Parameters:
  ///   - latitude: `Double`. In degrees, from -90 to 90.
  ///   - longitude: `Double`. In degrees, from -360 to 360.
  public init?(latitude: Double, longitude: Double) {
    guard abs(latitude) <= 90, abs(longitude) <= 360 else { return nil }
    self.latitude = latitude
    self.longitude =
      switch longitude {
      case ..<(-180): longitude + 360
      case 180...: longitude - 360
      default: longitude
      }
  }
}

extension Coordinate: Interpolatable {
  /// `value(towards:at:)` follows the shortest way, also across the date line and the poles.
  ///
  /// The numbers for latitude and longitude jump there, but the direction that points straight up
  /// does not. That direction is therefore moved instead. Between places a hundred meters apart,
  /// the result is correct to a hundredth of a millimeter.
  ///
  /// - Parameters:
  ///   - next: `Coordinate`. The next reading.
  ///   - fraction: `Double`. How much of the time to the next reading has passed, from 0 to 1.
  /// - Returns: `Coordinate`. The place at that moment.
  public func value(towards next: Coordinate, at fraction: Double) -> Coordinate {
    let start = up
    return Coordinate(up: start + (next.up - start) * fraction)
  }

  /// `up` is the direction that points straight up at this place.
  ///
  /// `SIMD3<Double>`. Towards longitude 0 on the equator, longitude 90 on the equator, and the
  /// north pole. Of length 1.
  private var up: SIMD3<Double> {
    let latitude = SineCosine(degrees: latitude)
    let longitude = SineCosine(degrees: longitude)
    return SIMD3(
      latitude.cosine * longitude.cosine, latitude.cosine * longitude.sine, latitude.sine)
  }

  /// `init(up:)` finds the place where a direction points straight up.
  ///
  /// - Parameter up: `SIMD3<Double>`. The direction, with any length.
  private init(up: SIMD3<Double>) {
    let longitude = SineCosine(sine: up.y, cosine: up.x).radians * 180 / .pi
    let outwards = (up.x * up.x + up.y * up.y).squareRoot()
    self.latitude = SineCosine(sine: up.z, cosine: outwards).radians * 180 / .pi
    self.longitude = longitude < 180 ? longitude : -180
  }
}
