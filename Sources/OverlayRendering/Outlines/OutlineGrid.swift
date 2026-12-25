// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import OverlayModel
import simd

/// `OutlineGrid` divides the rectangle around an outline into cells.
///
/// ## Purpose
///
/// A letter has about twenty curves, but a pixel is close to one or two of them at most. The
/// graphics processor therefore finds the cell that a pixel is in, and only looks at the curves
/// there.
///
/// Cells should always be about as large on the screen. The same grid is used until an outline is
/// drawn at twice or at half the size.
struct OutlineGrid {
  /// `cellSize` is how large a cell is on the screen.
  ///
  /// `Double`. In pixels, when the outline is as small as the grid allows. Smaller cells take
  /// longer to prepare, and larger ones take longer to draw.
  private static let cellSize = 6.0

  /// `mostCells` is how many cells can be next to each other.
  ///
  /// `Double`. Enough for a shape that fills a picture in 4K. The cells of larger shapes grow.
  private static let mostCells = 512.0

  /// `detail` tells for which sizes the grid is made.
  ///
  /// `Int`. One unit of the outline has at least 2 to the power of this number of pixels, and less
  /// than twice as many.
  let detail: Int

  /// `topLeft` is where the first cell begins.
  ///
  /// `SIMD2<Double>`. In units of the outline.
  let topLeft: SIMD2<Double>

  /// `columns` is how many cells are next to each other.
  ///
  /// `Int`. At least 1.
  let columns: Int

  /// `rows` is how many cells are below each other.
  ///
  /// `Int`. At least 1.
  let rows: Int

  /// `cell` is the size of a cell.
  ///
  /// `SIMD2<Double>`. The width and the height, in units of the outline.
  let cell: SIMD2<Double>

  /// `margin` is how far a cell also knows the curves around it.
  ///
  /// `Double`. In units of the outline. At least half a pixel, so that a pixel whose middle is in a
  /// cell finds everything there.
  let margin: Double

  /// `init(around:scale:)` finds the right cells for an outline.
  ///
  /// - Parameters:
  ///   - outline: `Outline`. The shape. It must not be empty.
  ///   - scale: `Double`. How many pixels one of its units has.
  init(around outline: Outline, scale: Double) {
    detail = min(max(scale.exponent, -30), 30)
    let pixels = exp2(Double(detail))
    let size = outline.bottomRight - outline.topLeft
    let count = (size * pixels / Self.cellSize).rounded(.up)
      .clamped(lowerBound: .one, upperBound: SIMD2(repeating: Self.mostCells))
    topLeft = outline.topLeft
    columns = Int(count.x)
    rows = Int(count.y)
    cell = size / count
    margin = 0.501 / pixels
  }
}
