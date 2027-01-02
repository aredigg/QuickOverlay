// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

/// `PlacementGrid` divides a picture into cells.
///
/// ## Purpose
///
/// Items that fill whole cells are always lined up, and have the same distance from each other.
public struct PlacementGrid: Hashable, Sendable {
  /// `standard` is how many cells the shorter side of a picture has, if nobody has decided
  /// otherwise.
  ///
  /// `Int`. A normal video then has 16 × 9 cells.
  public static let standard = 9

  /// `range` is how many cells the shorter side can have.
  ///
  /// `ClosedRange<Int>`. Numbers cannot be read in smaller cells.
  public static let range = 3...36

  /// `counts` is how many cells there are.
  ///
  /// `SIMD2<Double>`. Columns and rows. Whole numbers, at least 1.
  public let counts: SIMD2<Double>

  /// `cell` is the width and height of a cell.
  ///
  /// `SIMD2<Double>`. In units of 1/1080 of the shorter side of the picture. Nearly a square.
  public let cell: SIMD2<Double>

  /// `init(dividing:into:)` divides a picture.
  ///
  /// - Parameters:
  ///   - space: `SIMD2<Double>`. The width and height of the picture.
  ///   - count: `Int`. How many cells the shorter side has.
  public init(dividing space: SIMD2<Double>, into count: Int) {
    let count = Double(min(max(count, Self.range.lowerBound), Self.range.upperBound))
    counts = (space / space.min() * count).rounded(.toNearestOrAwayFromZero)
    cell = space / counts
  }

  /// `cells(nearestTo:)` finds the cells that an item fills.
  ///
  /// - Parameter frame: `ItemFrame`. Where the item is, and how large.
  /// - Returns: `ItemFrame`. At least one whole cell, and never outside of the picture. The same
  ///   space again if it is made of whole cells already.
  func cells(nearestTo frame: ItemFrame) -> ItemFrame {
    let span = pointwiseMin(
      pointwiseMax((frame.size / cell).rounded(.toNearestOrAwayFromZero), .one), counts)
    let start = (frame.low / cell + (frame.size / cell - span) / 2)
      .rounded(.toNearestOrAwayFromZero)
    let low = pointwiseMin(pointwiseMax(start, .zero), counts - span)
    return ItemFrame(around: (low + span / 2) * cell, size: span * cell)
  }
}
