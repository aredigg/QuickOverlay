// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import OverlayFoundation
import TestSupport
import Testing

@testable import OverlayModel

/// `ItemOrderTests` guards what is in front, what is hidden, and where copies are.
@Suite(.usesFonts) struct ItemOrderTests {
  /// `wide` is the size of the picture.
  ///
  /// `SIMD2<Double>`. That of a normal video.
  private let wide = SIMD2<Double>(1920, 1080)

  /// `row(_:)` puts numbers of 324 × 144 on a picture.
  ///
  /// - Parameter places: `[Double]`. Where the middle of each of them is, from the left edge.
  /// - Returns: `[OverlayItem]`. From back to front.
  private func row(_ places: [Double]) -> [OverlayItem] {
    places.map { OverlayItem(ItemTemplate(.speed, as: .digits), at: [$0, 500], in: wide) }
  }

  /// `oneStepIsAlwaysSeen(_:_:expected:)` fails if a command does not bring an item where it says,
  /// if the user has to choose it again and again because of items that are somewhere else, or if
  /// several items change their order among each other.
  ///
  /// The first, third and fourth item cover each other. The second one is alone.
  ///
  /// - Parameters:
  ///   - chosen: `[Int]`. The selected items.
  ///   - order: `ItemOrder`. The command.
  ///   - expected: `[Int]`. All items afterwards, from back to front.
  @Test(
    arguments: [
      ([0], .forward, [1, 2, 0, 3]), ([0], .front, [1, 2, 3, 0]), ([3], .backward, [0, 1, 3, 2]),
      ([3], .back, [3, 0, 1, 2]), ([1], .forward, [0, 1, 2, 3]), ([0, 2], .forward, [1, 3, 0, 2]),
      ([2, 3], .backward, [2, 3, 0, 1]), ([0, 2], .front, [1, 3, 0, 2]),
      ([3], .forward, [0, 1, 2, 3]), ([2, 3], .forward, [0, 1, 2, 3]),
      ([0, 1, 2, 3], .front, [0, 1, 2, 3]),
    ] as [([Int], ItemOrder, [Int])])
  func oneStepIsAlwaysSeen(_ chosen: [Int], _ order: ItemOrder, expected: [Int]) {
    let items = row([300, 1500, 400, 500])
    let ids = Set(chosen.map { items[$0].id })
    let changed = items.ordering(ids, to: order, in: ItemLayout(items, in: wide))
    #expect(changed.map { item in items.firstIndex { $0.id == item.id } } == expected)
  }

  /// `theOrderDoesNotChangeStacks()` fails if items in a stack change places, because one of them
  /// was brought to the front.
  @Test func theOrderDoesNotChangeStacks() {
    let start = row([300, 300, 300])
    let items = start.indices.reduce(start) { items, index in
      items.stacking([start[index].id], at: [0, 360 - Double(index)], in: wide)
    }
    let layout = ItemLayout(items, in: wide)
    let after = items.ordering([items[0].id], to: .front, in: layout)
    #expect(after != items)
    for item in items {
      #expect(ItemLayout(after, in: wide).frame(of: item) == layout.frame(of: item))
    }
  }

  /// `hiddenItemsTakeNoSpace()` fails if a hidden item leaves a hole in a stack, if it is drawn, or
  /// if it comes back at another place.
  @Test func hiddenItemsTakeNoSpace() {
    var items = row([300, 300, 300])
    for index in items.indices {
      items[index] = items[index].placed(at: PlacementZone(at: .zero, in: wide))
      items[index].row = index
    }
    let before = ItemLayout(items, in: wide)
    items[1].isHidden = true
    let after = ItemLayout(items, in: wide)
    #expect(after.frame(of: items[2]) == before.frame(of: items[1]))
    let overlay = ItemOverlay(items, in: [:], layout: after, locale: Locale(identifier: "en_US"))
    #expect(overlay.list(at: VideoTime(nanoseconds: 0), with: Typesetter()).elements.count == 2)
    let new = OverlayItem(ItemTemplate(.speed, as: .digits), at: .zero, in: wide)
    items = (items + [new]).stacking([new.id], at: [200, 200], in: wide)
    items[1].isHidden = false
    let last = ItemLayout(items, in: wide)
    let tops = items.map { last.frame(of: $0).low.y }
    #expect(tops == [54, 222, 558, 390])
  }

  /// `copiesCanBeSeen(at:as:)` fails if a copy is exactly on top of its original, if it is outside
  /// of the picture, between two cells or elsewhere than beside the original in a stack, or if it
  /// is locked.
  ///
  /// - Parameters:
  ///   - point: `SIMD2<Double>`. Where the original is.
  ///   - mode: `PlacementMode`. How it was placed.
  /// - Throws: `any Error`. If there is no copy.
  @Test(
    arguments: [[0, 0], [1920, 1080], [960, 540], [1920, 0]] as [SIMD2<Double>],
    PlacementMode.allCases)
  func copiesCanBeSeen(at point: SIMD2<Double>, as mode: PlacementMode) throws {
    var items = row([500, 600])
    let layout = ItemLayout(items, in: wide)
    for index in items.indices {
      let frame = ItemFrame(around: point, size: items[index].size)
      let inside = frame.moved(by: frame.offset(toFitInto: wide))
      items[index] = items[index].placed(at: inside, in: layout, as: mode)
      (items[index].isLocked, items[index].row) = (true, index)
    }
    let (all, copies) = items.duplicating([items[0].id], in: ItemLayout(items, in: wide))
    let after = ItemLayout(all, in: wide)
    let copy = try #require(all.last)
    let (old, new) = (after.frame(of: items[0]), after.frame(of: copy))
    #expect(copies == [copy.id] && !copy.isLocked && copy.size == items[0].size)
    #expect(new.offset(toFitInto: wide) == .zero && new != old)
    switch mode {
    case .free: #expect(pointwiseMax(new.low - old.low, old.low - new.low) == [24, 24])
    case .grid: #expect(after.grid.cells(nearestTo: new) == new)
    case .position: #expect(all.map(\.row) == [0, 2, 1])
    }
  }
}
