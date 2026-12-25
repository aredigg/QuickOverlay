// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import simd

/// `DisplayTransform` says where a group is, how it is turned, and how large it is.
///
/// ## Purpose
///
/// An item draws around its own zero point and does not know where the user has placed it. Shapes
/// are never stretched to one side, so a round dial stays round and lines keep an even thickness.
public struct DisplayTransform: Sendable, Hashable {
  /// `offset` is where the zero point of the group ends up.
  ///
  /// `SIMD2<Double>`. To the right and down, in units of the group around it.
  public let offset: SIMD2<Double>

  /// `direction` is where the group's own direction to the right ends up.
  ///
  /// `SIMD2<Double>`. Its length is the scale. Turning and scaling many points this way needs no
  /// angles.
  public let direction: SIMD2<Double>

  /// `init(offset:turn:scale:)` creates a transform, which changes nothing if no values are given.
  ///
  /// - Parameters:
  ///   - offset: `SIMD2<Double>`. Where the zero point ends up, to the right and down.
  ///   - turn: `Double`. How far the group is turned clockwise, in radians.
  ///   - scale: `Double`. How many times larger the group becomes.
  public init(offset: SIMD2<Double> = .zero, turn: Double = 0, scale: Double = 1) {
    self.offset = offset
    direction = scale * SIMD2(cos(turn), sin(turn))
  }

  /// `init(offset:direction:)` stores a transform that is already calculated.
  ///
  /// - Parameters:
  ///   - offset: `SIMD2<Double>`. Where the zero point ends up.
  ///   - direction: `SIMD2<Double>`. Where the direction to the right ends up.
  private init(offset: SIMD2<Double>, direction: SIMD2<Double>) {
    self.offset = offset
    self.direction = direction
  }

  /// `scale` is how many times larger the group becomes.
  ///
  /// `Double`. Zero or more.
  public var scale: Double { hypot(direction.x, direction.y) }

  /// `isVisible` tells if a group with this transform can be seen.
  ///
  /// `Bool`. `false` if it has no size, or if a number is missing.
  var isVisible: Bool { offset.isFinite && direction.isFinite && scale > 0 }

  /// `place(of:)` finds where a point of the group ends up.
  ///
  /// - Parameter point: `SIMD2<Double>`. A place in the group.
  /// - Returns: `SIMD2<Double>`. The same place in the group around it.
  public func place(of point: SIMD2<Double>) -> SIMD2<Double> {
    offset + turned(point)
  }

  /// `placing(_:)` combines this transform with that of a group inside.
  ///
  /// - Parameter inner: `DisplayTransform`. The transform of the group inside.
  /// - Returns: `DisplayTransform`. Does both at once: first `inner`, then this one.
  public func placing(_ inner: DisplayTransform) -> DisplayTransform {
    DisplayTransform(offset: place(of: inner.offset), direction: turned(inner.direction))
  }

  /// `turned(_:)` turns and scales a distance, but does not move it.
  ///
  /// - Parameter distance: `SIMD2<Double>`. To the right and down, in units of the group.
  /// - Returns: `SIMD2<Double>`. The same distance in units of the group around it.
  private func turned(_ distance: SIMD2<Double>) -> SIMD2<Double> {
    SIMD2(
      direction.x * distance.x - direction.y * distance.y,
      direction.y * distance.x + direction.x * distance.y)
  }
}

/// This extension checks places before they are drawn.
extension SIMD2<Double> {
  /// `isFinite` tells if both numbers are known.
  ///
  /// `Bool`. `false` if one of them is missing or endless.
  var isFinite: Bool { x.isFinite && y.isFinite }
}
