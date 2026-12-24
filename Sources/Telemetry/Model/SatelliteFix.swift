// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

/// `SatelliteFix` tells how well a receiver knew its place.
///
/// ## Purpose
///
/// Receivers go on writing their last place when they lose the satellites. Only this tells that it
/// was not measured.
public enum SatelliteFix: Int, Sendable, Comparable {
  /// `none` means that there were not enough satellites for a place.
  case none

  /// `flat` means that the place is known, but that the height was only assumed.
  ///
  /// Needs three satellites. Often called a 2D fix.
  case flat

  /// `full` means that place and height were measured.
  ///
  /// Needs four satellites or more. Often called a 3D fix.
  case full

  /// `<(_:_:)` tells if one fix is worse than another.
  ///
  /// - Parameters:
  ///   - left: `SatelliteFix`. The first one.
  ///   - right: `SatelliteFix`. The second one.
  /// - Returns: `Bool`. `true` if `left` is worse. `false` if they are equal.
  public static func < (left: SatelliteFix, right: SatelliteFix) -> Bool {
    left.rawValue < right.rawValue
  }
}
