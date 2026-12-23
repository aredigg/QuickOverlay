// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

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
