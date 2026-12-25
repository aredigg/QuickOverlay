// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import OverlayModel
import simd

/// `OutlineCutter` cuts the curves of an outline into the cells of a grid.
///
/// ## Purpose
///
/// Finds what each cell sees of a curve. A curve also decides, for everything to the right of it,
/// what is inside. So where it passes the left side of a cell, everything below that place is
/// changed as well. The cell learns this from an upright line along its left side. Cells further
/// down only have to know that it happened.
struct OutlineCutter {
  /// `grid` holds the cells.
  ///
  /// `OutlineGrid`. In units of the outline.
  private let grid: OutlineGrid

  /// `margin` is how far a cell sees beyond its sides.
  ///
  /// `SIMD2<Double>`. To the side and up or down, counted in cells.
  private let margin: SIMD2<Double>

  /// `pieces` holds what the cells see so far.
  ///
  /// `[(cell: Int, piece: OutlineCells.Piece)]`. Each piece with the number of its cell.
  private(set) var pieces: [(cell: Int, piece: OutlineCells.Piece)] = []

  /// `turns` tells how often the outline passes the left side of a column.
  ///
  /// `[Int32]`. For each cell, how much is new since the cell above it.
  private var turns: [Int32]

  /// `windings` tells how often the outline goes around the upper left corner of each cell.
  ///
  /// `[Int32]`. Row by row from the top left. 0 means that the corner is outside.
  var windings: [Int32] {
    var windings = turns
    for number in windings.indices.dropFirst(grid.columns) {
      windings[number] += windings[number - grid.columns]
    }
    return windings
  }

  /// `init(grid:)` creates a cutter that has not seen a curve yet.
  ///
  /// - Parameter grid: `OutlineGrid`. The cells.
  init(grid: OutlineGrid) {
    self.grid = grid
    margin = grid.margin / grid.cell
    turns = [Int32](repeating: 0, count: grid.columns * grid.rows)
  }

  /// `cut(_:)` finds everything that a curve changes.
  ///
  /// - Parameter curve: `Outline.Curve`. One piece of the outline.
  mutating func cut(_ curve: Outline.Curve) {
    let curve = SteadyCurve(
      start: (curve.start - grid.topLeft) / grid.cell,
      control: (curve.control - grid.topLeft) / grid.cell,
      end: (curve.end - grid.topLeft) / grid.cell)
    for row in Self.cells(from: curve.start.y, to: curve.end.y, margin: margin.y, of: grid.rows) {
      let (top, bottom) = (Double(row) - margin.y, Double(row + 1) + margin.y)
      let inRow = curve.times(from: top, to: bottom, along: 1)
      let (from, to) = (curve.blend(inRow.from, inRow.from).x, curve.blend(inRow.to, inRow.to).x)
      for column in Self.cells(from: from, to: to, margin: margin.x, of: grid.columns) {
        let (left, right) = (Double(column) - margin.x, Double(column + 1) + margin.x)
        let inColumn = curve.times(from: left, to: right, along: 0)
        let (from, to) = (max(inRow.from, inColumn.from), min(inRow.to, inColumn.to))
        add(curve.part(from: from, to: to), column: column, row: row)
      }
    }
    addTurns(of: curve)
  }

  /// `addTurns(of:)` tells the cells what is inside after a curve has passed their left side.
  ///
  /// - Parameter curve: `SteadyCurve`. One piece of the outline.
  private mutating func addTurns(of curve: SteadyCurve) {
    let isToTheRight = curve.start.x < curve.end.x
    let (low, high) = isToTheRight ? (curve.start.x, curve.end.x) : (curve.end.x, curve.start.x)
    let first = max(Int((low + margin.x).rounded(.up)), 0)
    let last = min(Int((high + margin.x).rounded(.up)), grid.columns)
    for column in first..<max(first, last) {
      let side = Double(column) - margin.x
      let time = curve.time(at: side, along: 0)
      let place = SIMD2(side, curve.blend(time, time).y)
      let below = Int((place.y + margin.y).rounded(.up))
      if below < grid.rows { turns[below * grid.columns + column] += isToTheRight ? -1 : 1 }
      for row in max(Int((place.y - margin.y).rounded(.down)), 0)..<min(below, grid.rows) {
        let end = SIMD2(side, Double(row + 1) + margin.y)
        let (from, to) = isToTheRight ? (end, place) : (place, end)
        add(
          SteadyCurve(start: from, control: (from + to) / 2, end: to), column: column, row: row)
      }
    }
  }

  /// `add(_:column:row:)` gives a piece to a cell.
  ///
  /// - Parameters:
  ///   - curve: `SteadyCurve`. The piece. Level lines are left out, because nothing is to the right
  ///     of them.
  ///   - column: `Int`. The column of the cell.
  ///   - row: `Int`. The row of the cell.
  private mutating func add(_ curve: SteadyCurve, column: Int, row: Int) {
    let corner = SIMD2(Double(column), Double(row)) - margin
    let size = 1 + 2 * margin
    func fraction(_ place: SIMD2<Double>) -> SIMD2<UInt16> {
      let fraction = ((place - corner) / size).clamped(lowerBound: .zero, upperBound: .one)
      return SIMD2<UInt16>(fraction * 65_535)
    }
    let piece = OutlineCells.Piece(
      start: fraction(curve.start), control: fraction(curve.control), end: fraction(curve.end))
    if piece.start.y != piece.end.y { pieces.append((row * grid.columns + column, piece)) }
  }

  /// `cells(from:to:margin:of:)` finds the cells that see something between two places.
  ///
  /// - Parameters:
  ///   - from: `Double`. One place, counted in cells.
  ///   - to: `Double`. The other place. It can be the smaller one.
  ///   - margin: `Double`. How far a cell sees beyond its sides.
  ///   - count: `Int`. How many cells there are.
  /// - Returns: `Range<Int>`. The numbers of the cells.
  private static func cells(
    from: Double, to: Double, margin: Double, of count: Int
  ) -> Range<Int> {
    let first = max(Int((min(from, to) - margin).rounded(.down)), 0)
    let last = min(Int((max(from, to) + margin).rounded(.up)), count)
    return first..<max(first, last)
  }
}
