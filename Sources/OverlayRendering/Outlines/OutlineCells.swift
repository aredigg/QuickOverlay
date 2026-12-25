// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import OverlayModel

/// `OutlineCells` is an outline in the form that the graphics processor reads.
///
/// ## Purpose
///
/// A pixel asks its cell two things: which curves are in there, and if the corner of the cell is
/// inside of the shape. Both together tell how much of the pixel is covered. Everything that is
/// farther away has already been counted here.
struct OutlineCells {
  /// `Cell` is one cell of the grid.
  ///
  /// ## Purpose
  ///
  /// The same structure is written in Metal's language in `Outlines.metal`.
  struct Cell: BitwiseCopyable {
    /// `first` is the place of its first piece.
    ///
    /// `UInt32`. Its pieces end where those of the next cell begin.
    let first: UInt32

    /// `winding` tells if the upper left corner is inside of the shape.
    ///
    /// `Int32`. How many times the outline goes around the corner. 0 means outside.
    let winding: Int32
  }

  /// `Piece` is the part of a curve that a cell sees.
  ///
  /// ## Purpose
  ///
  /// The same structure is written in Metal's language in `Outlines.metal`. Places are fractions
  /// of the cell with its margin, from 0 at the upper left to 65,535 at the lower right. This is
  /// finer than a thousandth of a pixel, and needs only half of the memory.
  struct Piece: BitwiseCopyable {
    /// `start` is where the piece begins.
    ///
    /// `SIMD2<UInt16>`. To the right and down.
    let start: SIMD2<UInt16>

    /// `control` is the point that the piece bends towards.
    ///
    /// `SIMD2<UInt16>`. To the right and down.
    let control: SIMD2<UInt16>

    /// `end` is where the piece ends.
    ///
    /// `SIMD2<UInt16>`. To the right and down.
    let end: SIMD2<UInt16>
  }

  /// `cells` holds all cells.
  ///
  /// `[Cell]`. Row by row from the top left. One more follows, where the pieces of the last one
  /// end.
  let cells: [Cell]

  /// `pieces` holds what the cells see.
  ///
  /// `[Piece]`. Those of the same cell are next to each other.
  let pieces: [Piece]

  /// `init(_:in:)` cuts an outline into cells.
  ///
  /// - Parameters:
  ///   - outline: `Outline`. The shape.
  ///   - grid: `OutlineGrid`. The cells.
  init(_ outline: Outline, in grid: OutlineGrid) {
    var cutter = OutlineCutter(grid: grid)
    for curve in outline.curves { cutter.cut(curve) }
    var ends = [UInt32](repeating: 0, count: grid.columns * grid.rows + 1)
    for found in cutter.pieces { ends[found.cell] += 1 }
    for number in ends.indices.dropFirst() { ends[number] += ends[number - 1] }
    let nothing = Piece(start: .zero, control: .zero, end: .zero)
    var pieces = [Piece](repeating: nothing, count: cutter.pieces.count)
    for found in cutter.pieces {
      ends[found.cell] -= 1
      pieces[Int(ends[found.cell])] = found.piece
    }
    cells = zip(ends, cutter.windings + [0]).map { Cell(first: $0, winding: $1) }
    self.pieces = pieces
  }
}
