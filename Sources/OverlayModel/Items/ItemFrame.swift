// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

/// `ItemFrame` is the space that one or several items take on a picture.
///
/// ## Purpose
///
/// Finding an item below the mouse, moving it and keeping it on the picture all need its edges, and
/// not only its middle.
public struct ItemFrame: Hashable, Sendable {
  /// `low` is the top left corner.
  ///
  /// `SIMD2<Double>`. From the top left corner of the picture, in units of 1/1080 of its shorter
  /// side.
  public let low: SIMD2<Double>

  /// `high` is the bottom right corner.
  ///
  /// `SIMD2<Double>`. In the same units.
  public let high: SIMD2<Double>

  /// `middle` is the point in the middle.
  ///
  /// `SIMD2<Double>`. In the same units.
  public var middle: SIMD2<Double> { (low + high) / 2 }

  /// `size` is the width and height.
  ///
  /// `SIMD2<Double>`. Never negative.
  public var size: SIMD2<Double> { high - low }

  /// `init(around:size:)` creates the space around a point.
  ///
  /// - Parameters:
  ///   - middle: `SIMD2<Double>`. The point in the middle.
  ///   - size: `SIMD2<Double>`. The width and height.
  public init(around middle: SIMD2<Double>, size: SIMD2<Double>) {
    (low, high) = (middle - size / 2, middle + size / 2)
  }

  /// `init(_:)` creates the smallest space that several others fit into.
  ///
  /// The result is `nil` if there are none.
  ///
  /// - Parameter frames: `[ItemFrame]`. The others.
  public init?(_ frames: [ItemFrame]) {
    guard let first = frames.first else { return nil }
    low = frames.map(\.low).reduce(first.low, pointwiseMin)
    high = frames.map(\.high).reduce(first.high, pointwiseMax)
  }

  /// `moved(by:)` is the same space at another place.
  ///
  /// - Parameter way: `SIMD2<Double>`. How far to the right and down.
  /// - Returns: `ItemFrame`. Of the same size.
  public func moved(by way: SIMD2<Double>) -> ItemFrame {
    ItemFrame(around: middle + way, size: size)
  }

  /// `contains(_:)` tells if a point is inside.
  ///
  /// - Parameter point: `SIMD2<Double>`. From the top left corner of the picture.
  /// - Returns: `Bool`. Also `true` at the edge.
  public func contains(_ point: SIMD2<Double>) -> Bool {
    all(point .>= low) && all(point .<= high)
  }

  /// `overlap(with:)` tells how much of two spaces is the same.
  ///
  /// - Parameter other: `ItemFrame`. The other one.
  /// - Returns: `Double`. The area, in square units. 0 if they do not touch.
  func overlap(with other: ItemFrame) -> Double {
    let common = pointwiseMax(
      pointwiseMin(high, other.high) - pointwiseMax(low, other.low), .zero)
    return common.x * common.y
  }

  /// `offset(toFitInto:margin:)` tells how far this must be moved to be completely on the picture.
  ///
  /// - Parameters:
  ///   - space: `SIMD2<Double>`. The width and height of the picture.
  ///   - margin: `Double`. How far it stays away from the edges at least.
  /// - Returns: `SIMD2<Double>`. As little as possible. If it is too large for the picture, its
  ///   middle gets into the middle.
  func offset(toFitInto space: SIMD2<Double>, margin: Double = 0) -> SIMD2<Double> {
    let least = pointwiseMin(size / 2 + margin, space / 2)
    return pointwiseMin(pointwiseMax(middle, least), space - least) - middle
  }
}
