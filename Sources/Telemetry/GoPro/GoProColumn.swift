// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

/// `GoProColumn` holds the values of one axis, or of one part of a reading.
///
/// ## Purpose
///
/// A sensor often measures several things at once, such as latitude, longitude and height. Each of
/// them has its own unit.
public struct GoProColumn: Equatable, Sendable {
  /// `unit` is the unit that the camera names.
  ///
  /// `String?`. Such as "m/s²". `nil` if the camera names none.
  public let unit: String?

  /// `values` holds one value for each reading.
  ///
  /// `[Double]`. In the unit of the camera. `Double.nan` for everything that is no number.
  public internal(set) var values: [Double]
}
