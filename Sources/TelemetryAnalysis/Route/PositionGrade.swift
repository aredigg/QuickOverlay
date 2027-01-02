// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

/// `PositionGrade` tells in one word how exact the positions of a receiver are.
///
/// ## Purpose
///
/// Few people know what a dilution of 3.2 means. The limits are those that are common for
/// satellites. GoPro calls everything below 5 good.
public enum PositionGrade: Int, Sendable, CaseIterable, Comparable {
  /// `poor` is a dilution above 10, or no position at all.
  case poor

  /// `usable` is a dilution from 5 to 10.
  case usable

  /// `good` is a dilution from 2 to 5.
  case good

  /// `excellent` is a dilution below 2.
  case excellent

  /// `init(dilution:)` finds the grade.
  ///
  /// - Parameter dilution: `Double`. How badly the satellites are spread over the sky. 1 is best.
  ///   Infinite if there is no position.
  init(dilution: Double) {
    self =
      switch dilution {
      case ..<2: .excellent
      case ..<5: .good
      case ...10: .usable
      default: .poor
      }
  }

  /// `<(_:_:)` tells which grade is worse.
  ///
  /// - Parameters:
  ///   - left: `PositionGrade`. One grade.
  ///   - right: `PositionGrade`. Another one.
  /// - Returns: `Bool`. `true` if the first one is worse.
  public static func < (left: PositionGrade, right: PositionGrade) -> Bool {
    left.rawValue < right.rawValue
  }
}
