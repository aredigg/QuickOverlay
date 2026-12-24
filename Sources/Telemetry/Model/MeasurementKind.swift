// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

/// `MeasurementKind` tells what was measured, no matter by which device.
///
/// ## Purpose
///
/// Every maker has other names for the same thing. Items and exports only know these ones, so they
/// work with every device.
public enum MeasurementKind: String, Sendable, CaseIterable {
  /// `place` is the latitude and longitude.
  case place

  /// `height` is the height above sea level.
  case height

  /// `ellipsoidHeight` is the height above the simple shape that satellite systems use for the
  /// Earth.
  ///
  /// It differs from the height above sea level by up to 100 meters.
  case ellipsoidHeight

  /// `groundSpeed` is the speed along the ground, without climbing and falling.
  case groundSpeed

  /// `spaceSpeed` is the speed in all three directions.
  case spaceSpeed

  /// `satelliteTime` is the date and time of day from the satellites.
  case satelliteTime

  /// `satelliteFix` tells if the receiver knew its place.
  case satelliteFix

  /// `dilution` tells how badly the satellites are spread over the sky.
  ///
  /// A place is more uncertain by this factor. 1 is ideal, and everything above 5 is bad. Often
  /// called DOP.
  case dilution
}
