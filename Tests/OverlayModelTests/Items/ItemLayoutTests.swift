// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Testing

@testable import OverlayModel

/// `ItemLayoutTests` guards that items on a grid are lined up on every picture.
@Suite struct ItemLayoutTests {
  /// `aPictureIsDividedEvenly(_:into:counts:)` fails if cells do not fill the picture, if they are
  /// far from being squares, or if a damaged file can ask for no cells or for a million of them.
  ///
  /// - Parameters:
  ///   - space: `SIMD2<Double>`. The width and height of the picture.
  ///   - count: `Int`. How many cells the shorter side shall have.
  ///   - counts: `SIMD2<Double>`. How many columns and rows there must be.
  @Test(
    arguments: [
      ([1920, 1080], 9, [16, 9]), ([1080, 1920], 9, [9, 16]), ([1440, 1080], 9, [12, 9]),
      ([1080, 1080], 12, [12, 12]), ([2538, 1080], 9, [21, 9]), ([1920, 1080], 0, [5, 3]),
      ([1920, 1080], 1_000_000, [64, 36]),
    ] as [(SIMD2<Double>, Int, SIMD2<Double>)])
  func aPictureIsDividedEvenly(
    _ space: SIMD2<Double>, into count: Int, counts: SIMD2<Double>
  ) {
    let grid = PlacementGrid(dividing: space, into: count)
    #expect(grid.counts == counts && grid.cell * grid.counts == space)
    #expect((0.9...1.15).contains(grid.cell.x / grid.cell.y))
  }

  /// `itemsFillWholeCells(_:size:start:span:)` fails if an item gets other cells than the nearest
  /// ones, if it vanishes because it is small, or if it reaches beyond the picture.
  ///
  /// - Parameters:
  ///   - middle: `SIMD2<Double>`. Where the middle of the item is.
  ///   - size: `SIMD2<Double>`. Its width and height.
  ///   - start: `SIMD2<Double>`. The column and the row of its first cell, from 0.
  ///   - span: `SIMD2<Double>`. How many columns and rows it must have.
  @Test(
    arguments: [
      ([180, 180], [360, 360], [0, 0], [3, 3]), ([650, 300], [324, 144], [4, 2], [3, 1]),
      ([700, 310], [324, 144], [4, 2], [3, 1]), ([730, 310], [324, 144], [5, 2], [3, 1]),
      ([60, 60], [20, 10], [0, 0], [1, 1]), ([1900, 1070], [324, 324], [13, 6], [3, 3]),
      ([-400, 540], [240, 120], [0, 4], [2, 1]), ([960, 540], [4000, 3000], [0, 0], [16, 9]),
    ] as [(SIMD2<Double>, SIMD2<Double>, SIMD2<Double>, SIMD2<Double>)])
  func itemsFillWholeCells(
    _ middle: SIMD2<Double>, size: SIMD2<Double>, start: SIMD2<Double>, span: SIMD2<Double>
  ) {
    let grid = PlacementGrid(dividing: [1920, 1080], into: 9)
    let frame = grid.cells(nearestTo: ItemFrame(around: middle, size: size))
    #expect(frame.low == start * 120 && frame.size == span * 120)
    #expect(grid.cells(nearestTo: frame) == frame)
  }

  /// `gridItemsFindNewCells(in:)` fails if an item on the grid is between two cells on a picture of
  /// another shape, if it leaves its corner there, or if an item that was placed freely is pulled
  /// to the grid too.
  ///
  /// - Parameter space: `SIMD2<Double>`. The width and height of the other picture.
  @Test(arguments: [[1080, 1920], [1440, 1080], [2538, 1080]] as [SIMD2<Double>])
  func gridItemsFindNewCells(in space: SIMD2<Double>) {
    let wide = ItemLayout([], in: [1920, 1080])
    let free = OverlayItem(ItemTemplate(.height, as: .digits), at: [1700, 900], in: wide.space)
    let item = free.placed(
      at: ItemFrame(around: [1700, 900], size: free.size), in: wide, as: .grid)
    #expect(item.mode == .grid && item.size == [360, 120])
    let other = OverlayItem(ItemTemplate(.height, as: .digits), at: [1700, 900], in: wide.space)
    let layout = ItemLayout([item, other], in: space)
    let (frame, cell, counts) = (layout.frame(of: item), layout.grid.cell, layout.grid.counts)
    for (edge, number) in [(frame.low, counts - [3, 2]), (frame.high, counts - [0, 1])] {
      let distance = edge / cell - number
      #expect(pointwiseMax(distance, -distance).max() < 0.001)
    }
    #expect(layout.frame(of: other).middle == space - [220, 180])
  }

  /// `newItemsOnTheGridAreBesideEachOther()` fails if a new item is between the cells although the
  /// user has chosen the grid, or if it hides another one although there is room elsewhere.
  @Test func newItemsOnTheGridAreBesideEachOther() {
    var items: [OverlayItem] = []
    for _ in 0..<9 {
      let layout = ItemLayout(items, in: [1920, 1080])
      items.append(
        OverlayItem(ItemTemplate(.speed, as: .dial), beside: items, in: layout, as: .grid))
    }
    let layout = ItemLayout(items, in: [1920, 1080])
    let frames = items.map(layout.frame)
    #expect(items.allSatisfy { $0.mode == .grid } && frames[0].low == [0, 720])
    for (number, frame) in frames.enumerated() {
      #expect(frame.size == [360, 360] && layout.grid.cells(nearestTo: frame) == frame)
      #expect(frames.dropFirst(number + 1).allSatisfy { $0.overlap(with: frame) == 0 })
    }
  }

  /// `nothingIsCutOffElsewhere(as:in:)` fails if an item that was placed on a wide video is partly
  /// outside of a picture of another shape, if its proportions change there, or if it stays small
  /// on the wide video because the user has moved it on the small one.
  ///
  /// - Parameters:
  ///   - mode: `PlacementMode`. How the items are placed.
  ///   - space: `SIMD2<Double>`. The width and height of the other picture.
  @Test(
    arguments: [PlacementMode.free, .position],
    [[1080, 1920], [1080, 1080], [3840, 1080]] as [SIMD2<Double>])
  func nothingIsCutOffElsewhere(as mode: PlacementMode, in space: SIMD2<Double>) {
    let wide = ItemLayout([], in: [1920, 1080])
    let sizes: [SIMD2<Double>] = [[324, 324], [1500, 300], [500, 1000]]
    let items = sizes.flatMap { size in
      stride(from: 0.0, through: 1, by: 0.125).map { part in
        let frame = ItemFrame(around: part * wide.space, size: size)
        return OverlayItem(ItemTemplate(.speed, as: .bar), at: .zero, in: wide.space)
          .placed(at: frame.moved(by: frame.offset(toFitInto: wide.space)), in: wide, as: .free)
          .placed(at: frame, in: wide, as: mode)
      }
    }
    for item in items {
      let layout = ItemLayout([item], in: space)
      let frame = layout.frame(of: item)
      #expect(frame.offset(toFitInto: space) == .zero && all(frame.size .<= space))
      #expect(abs(frame.size.x / frame.size.y - item.size.x / item.size.y) < 0.001)
      let moved = item.placed(at: frame, in: layout, as: mode)
      #expect(moved.size == item.size)
    }
  }
}
