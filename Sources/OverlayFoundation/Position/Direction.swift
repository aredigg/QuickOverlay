// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Darwin

/// `Direction` is a direction on a map, such as a course or the heading of a compass.
///
/// ## Purpose
///
/// Directions start again at north. The ordinary average of 350 and 10 degrees is 180, which is
/// south. With a type of their own, they cannot be treated as ordinary numbers by mistake.
public struct Direction: Interpolatable, Hashable {
  /// `radians` is the angle from north.
  ///
  /// `Double`. In radians, clockwise from 0 up to, but not including, a full turn.
  public let radians: Double

  /// `init(radians:)` creates a direction from any angle.
  ///
  /// - Parameter radians: `Double`. Clockwise from north. The result is `nil` if it is not a
  ///   number, or has no end.
  public init?(radians: Double) {
    guard radians.isFinite else { return nil }
    self.init(finite: radians)
  }

  /// `init(finite:)` leaves out all full turns.
  ///
  /// - Parameter radians: `Double`. Clockwise from north.
  private init(finite radians: Double) {
    let full = 2 * Double.pi
    let rest = abs(radians) < full ? radians : radians.truncatingRemainder(dividingBy: full)
    let positive = rest < 0 ? rest + full : rest
    self.radians = positive < full ? positive : 0
  }

  /// `value(towards:at:)` turns evenly to the side that is nearest.
  ///
  /// - Parameters:
  ///   - next: `Direction`. The next reading.
  ///   - fraction: `Double`. How much of the time to the next reading has passed, from 0 to 1.
  /// - Returns: `Direction`. The direction at that moment.
  public func value(towards next: Direction, at fraction: Double) -> Direction {
    let turn = remainder(next.radians - radians, 2 * .pi)
    return Direction(finite: radians + turn * fraction)
  }
}
