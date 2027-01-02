// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Testing

@testable import OverlayModel

/// `ItemStepTests` guards that items can be moved exactly with the arrow keys.
@Suite struct ItemStepTests {
  /// `wide` is the size of the picture.
  ///
  /// `SIMD2<Double>`. That of a normal video.
  private let wide = SIMD2<Double>(1920, 1080)

  /// `items(at:as:)` makes numbers of 324 × 144.
  ///
  /// - Parameters:
  ///   - places: `[SIMD2<Double>]`. Where the middle of each of them is.
  ///   - mode: `PlacementMode`. How they are placed.
  /// - Returns: `[OverlayItem]`. From back to front, and from the edge on in a stack.
  private func items(at places: [SIMD2<Double>], as mode: PlacementMode) -> [OverlayItem] {
    places.enumerated().map { row, place in
      let new = OverlayItem(ItemTemplate(.speed, as: .digits), at: place, in: wide)
      let frame = ItemFrame(around: place, size: new.size)
      var item = new.placed(at: frame, in: ItemLayout([], in: wide), as: mode)
      item.row = row
      return item
    }
  }

  /// `freeItemsMoveExactly()` fails if an arrow moves a free item by something else than what was
  /// asked for, if it leaves the picture, or if several lose their distance at the edge.
  @Test func freeItemsMoveExactly() {
    var items = items(at: [[500, 300], [900, 305], [162, 1000]], as: .free)
    func step(_ count: Int, _ direction: StepDirection, units: Double) -> [SIMD2<Double>] {
      for _ in 0..<count {
        items = items.stepping(
          Set(items.prefix(2).map(\.id)), direction, units: units,
          in: ItemLayout(items, in: wide))
      }
      return items.map { $0.place.point(in: wide) }
    }
    #expect(step(3, .right, units: 1) == [[503, 300], [903, 305], [162, 1000]])
    #expect(step(1, .down, units: 10) == [[503, 310], [903, 315], [162, 1000]])
    #expect(step(50, .left, units: 10) == [[162, 310], [562, 315], [162, 1000]])
    #expect(step(50, .up, units: 10) == [[162, 72], [562, 77], [162, 1000]])
  }

  /// `gridItemsMoveByCells()` fails if an item on the grid is between two cells after a step, or if
  /// several lose their places beside each other at the edge.
  @Test func gridItemsMoveByCells() {
    var items = items(at: [[180, 60], [900, 300]], as: .grid)
    let ids = Set(items.map(\.id))
    for (direction, lows) in [
      (.right, [[120, 0], [840, 240]]), (.down, [[120, 120], [840, 360]]),
      (.left, [[0, 120], [720, 360]]), (.left, [[0, 120], [720, 360]]),
    ] as [(StepDirection, [SIMD2<Double>])] {
      items = items.stepping(ids, direction, units: 1, in: ItemLayout(items, in: wide))
      let layout = ItemLayout(items, in: wide)
      #expect(
        items.map { layout.frame(of: $0).low } == lows && items.allSatisfy { $0.mode == .grid })
    }
  }

  /// `stackedItemsChangePlaces(from:_:_:expected:)` fails if the order of a stack cannot be changed
  /// with the arrow keys, if an item cannot be taken to another position, or if it appears at the
  /// far side there.
  ///
  /// Three items are at the first position, and one is at the one below it.
  ///
  /// - Parameters:
  ///   - start: `SIMD2<Double>`. The point that belongs to the first position.
  ///   - chosen: `[Int]`. The items that are moved.
  ///   - direction: `StepDirection`. The arrow.
  ///   - expected: `[Int]`. All items from top to bottom, and then from left to right.
  @Test(
    arguments: [
      ([0, 0], [0], .down, [1, 0, 2, 3]), ([0, 0], [2], .up, [0, 2, 1, 3]),
      ([0, 0], [0], .up, [0, 1, 2, 3]), ([0, 0], [2], .down, [0, 1, 2, 3]),
      ([0, 0], [0, 1], .down, [2, 0, 1, 3]), ([0, 0], [1, 2], .up, [1, 2, 0, 3]),
      ([0, 0], [1], .right, [0, 1, 2, 3]), ([0, 540], [2], .down, [0, 1, 2, 3]),
      ([0, 1080], [0], .up, [2, 0, 1, 3]), ([0, 1080], [0], .down, [2, 1, 0, 3]),
      ([0, 1080], [1, 2], .down, [0, 2, 1, 3]),
    ] as [(SIMD2<Double>, [Int], StepDirection, [Int])])
  func stackedItemsChangePlaces(
    from start: SIMD2<Double>, _ chosen: [Int], _ direction: StepDirection, expected: [Int]
  ) {
    let below = pointwiseMin(start + [0, 540], [1919, 1079])
    let places = [start, start, start, start.y > 1000 ? [1900, 1079] : below]
    let items = items(at: places, as: .position)
    let ids = Set(chosen.map { items[$0].id })
    let moved = items.stepping(ids, direction, units: 1, in: ItemLayout(items, in: wide))
    let layout = ItemLayout(moved, in: wide)
    let order = moved.indices.sorted {
      let (first, second) = (layout.frame(of: moved[$0]).low, layout.frame(of: moved[$1]).low)
      return start.y > 1000
        ? (first.x, first.y) < (second.x, second.y) : (first.y, first.x) < (second.y, second.x)
    }
    #expect(order == expected)
    let isAtEdge = chosen == [0] && direction == (start.y > 1000 ? .down : .up)
    #expect((moved == items) == (isAtEdge && start.y != 540))
  }
}
