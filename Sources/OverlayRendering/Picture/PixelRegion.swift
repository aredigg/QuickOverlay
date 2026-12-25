// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import simd

/// `PixelRegion` is a rectangle of whole pixels.
///
/// ## Purpose
///
/// Tells which part of a picture something can change. What changes nothing is left out, and layers
/// only cover the part that they need.
struct PixelRegion: Equatable {
  /// `empty` is a region without pixels.
  ///
  /// `PixelRegion`. For elements that change nothing.
  static let empty = PixelRegion(left: 0, top: 0, right: 0, bottom: 0)

  /// `farthest` is a place that is far outside of every picture.
  ///
  /// `Double`. In pixels. Larger numbers might not fit into a whole number.
  private static let farthest = 1e9

  /// `left` is the first column.
  ///
  /// `Int`. Counted from the left edge of the picture.
  let left: Int

  /// `top` is the first row.
  ///
  /// `Int`. Counted from the upper edge of the picture.
  let top: Int

  /// `right` is the column after the last one.
  ///
  /// `Int`. Counted from the left edge of the picture.
  let right: Int

  /// `bottom` is the row after the last one.
  ///
  /// `Int`. Counted from the upper edge of the picture.
  let bottom: Int

  /// `init(left:top:right:bottom:)` creates a region from its edges.
  ///
  /// - Parameters:
  ///   - left: `Int`. The first column.
  ///   - top: `Int`. The first row.
  ///   - right: `Int`. The column after the last one.
  ///   - bottom: `Int`. The row after the last one.
  init(left: Int, top: Int, right: Int, bottom: Int) {
    self.left = left
    self.top = top
    self.right = right
    self.bottom = bottom
  }

  /// `init(from:to:)` finds all pixels whose middle is inside of a rectangle.
  ///
  /// - Parameters:
  ///   - low: `SIMD2<Double>`. The upper left corner, in pixels.
  ///   - high: `SIMD2<Double>`. The lower right corner, in pixels. The region is empty if a number
  ///     is missing.
  init(from low: SIMD2<Double>, to high: SIMD2<Double>) {
    func whole(_ number: Double) -> Int {
      Int(Double.minimum(Double.maximum(number, -Self.farthest), Self.farthest))
    }
    left = whole((low.x + 0.5).rounded(.down))
    top = whole((low.y + 0.5).rounded(.down))
    right = whole((high.x - 0.5).rounded(.up))
    bottom = whole((high.y - 0.5).rounded(.up))
  }

  /// `init(_:)` creates the region of a whole picture.
  ///
  /// - Parameter size: `PictureSize`. The size of the picture.
  init(_ size: PictureSize) {
    self.init(left: 0, top: 0, right: size.width, bottom: size.height)
  }

  /// `isEmpty` tells if the region has no pixels.
  ///
  /// `Bool`. `true` if it has no width or no height.
  var isEmpty: Bool { left >= right || top >= bottom }

  /// `center` is the middle of the region.
  ///
  /// `SIMD2<Double>`. In pixels, from the top left of the picture.
  var center: SIMD2<Double> { SIMD2(Double(left + right), Double(top + bottom)) / 2 }

  /// `radius` is how far the corners are from the middle.
  ///
  /// `Double`. In pixels.
  var radius: Double { hypot(Double(right - left), Double(bottom - top)) / 2 }

  /// `intersection(_:)` finds the pixels that two regions share.
  ///
  /// - Parameter other: `PixelRegion`. The other region.
  /// - Returns: `PixelRegion`. Empty if they do not touch.
  func intersection(_ other: PixelRegion) -> PixelRegion {
    PixelRegion(
      left: max(left, other.left), top: max(top, other.top),
      right: min(right, other.right), bottom: min(bottom, other.bottom))
  }

  /// `union(_:)` finds the smallest region around two others.
  ///
  /// - Parameter other: `PixelRegion`. The other region.
  /// - Returns: `PixelRegion`. Empty regions do not count.
  func union(_ other: PixelRegion) -> PixelRegion {
    if isEmpty { return other }
    if other.isEmpty { return self }
    return PixelRegion(
      left: min(left, other.left), top: min(top, other.top),
      right: max(right, other.right), bottom: max(bottom, other.bottom))
  }
}
