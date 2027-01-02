// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import Testing

@testable import OverlayModel

/// `ItemStackTests` guards that items at the nine set positions are neatly stacked.
@Suite struct ItemStackTests {
  /// `wide` is the size of the picture in most tests.
  ///
  /// `SIMD2<Double>`. That of a normal video.
  private let wide = SIMD2<Double>(1920, 1080)

  /// `drop(_:at:on:)` puts new items on a picture, one after the other.
  ///
  /// - Parameters:
  ///   - styles: `[GaugeStyle]`. What the items look like. Their sizes are 324 × 324, 324 × 144 and
  ///     432 × 144.
  ///   - point: `SIMD2<Double>`. Where the user lets each of them go.
  ///   - items: `[OverlayItem]`. What is there already.
  /// - Returns: `[OverlayItem]`. All items, from back to front.
  private func drop(
    _ styles: [GaugeStyle], at point: SIMD2<Double>, on items: [OverlayItem] = []
  ) -> [OverlayItem] {
    styles.reduce(items) { items, style in
      let item = OverlayItem(ItemTemplate(.speed, as: style), at: point, in: wide)
      return (items + [item]).stacking([item.id], at: point, in: wide)
    }
  }

  /// `everyPositionIsInItsPlace(_:wide:high:)` fails if an item that is dropped in one of the nine
  /// parts of the picture gets to another position, if it is too close to the edge, or if it leaves
  /// its corner on a picture of another shape.
  ///
  /// - Parameters:
  ///   - point: `SIMD2<Double>`. Where the user lets a bar of 432 × 144 go.
  ///   - middle: `SIMD2<Double>`. Where its middle must be.
  ///   - high: `SIMD2<Double>`. Where its middle must be on a vertical video.
  @Test(
    arguments: [
      ([630, 350], [270, 126], [270, 126]), ([650, 350], [960, 126], [540, 126]),
      ([1290, 350], [1650, 126], [810, 126]), ([630, 370], [270, 540], [270, 960]),
      ([960, 540], [960, 540], [540, 960]), ([1290, 710], [1650, 540], [810, 960]),
      ([-50, 1200], [270, 954], [270, 1794]), ([1270, 730], [960, 954], [540, 1794]),
      ([1919, 1079], [1650, 954], [810, 1794]),
    ] as [(SIMD2<Double>, SIMD2<Double>, SIMD2<Double>)])
  func everyPositionIsInItsPlace(
    _ point: SIMD2<Double>, wide middle: SIMD2<Double>, high: SIMD2<Double>
  ) {
    let items = drop([.bar], at: point)
    #expect(items[0].mode == .position && items[0].size == [432, 144])
    #expect(ItemLayout(items, in: wide).frame(of: items[0]).middle == middle)
    #expect(ItemLayout(items, in: [1080, 1920]).frame(of: items[0]).middle == high)
  }

  /// `stacksAreEven(at:tops:lefts:)` fails if items at the same position hide each other, if their
  /// distances differ, or if they are not lined up at the edge to which the position belongs.
  ///
  /// - Parameters:
  ///   - point: `SIMD2<Double>`. Where a dial, a number and a bar are put, in this order.
  ///   - tops: `[Double]`. Where each of them must begin, from the upper edge.
  ///   - lefts: `[Double]`. Where each of them must begin, from the left edge.
  @Test(
    arguments: [
      ([0, 0], [54, 402, 570], [54, 54, 54]),
      ([1920, 1080], [702, 534, 366], [1542, 1542, 1434]),
      ([960, 540], [210, 558, 726], [798, 798, 744]),
    ] as [(SIMD2<Double>, [Double], [Double])])
  func stacksAreEven(at point: SIMD2<Double>, tops: [Double], lefts: [Double]) {
    let zone = PlacementZone(at: point, in: wide)
    let items = [GaugeStyle.dial, .digits, .bar].map {
      OverlayItem(ItemTemplate(.speed, as: $0), at: point, in: wide).placed(at: zone)
    }
    let layout = ItemLayout(items, in: wide)
    #expect(items.map { layout.frame(of: $0).low.y } == tops)
    #expect(items.map { layout.frame(of: $0).low.x } == lefts)
  }

  /// `aFullColumnGetsANeighbor(at:lefts:)` fails if items are put outside of the picture or on top
  /// of each other because there are too many for one column, if the new column is not beside the
  /// first one, or if an item that is dropped on the second column gets into the first one.
  ///
  /// - Parameters:
  ///   - point: `SIMD2<Double>`. Where five dials are put. Two of them fit below each other.
  ///   - lefts: `[Double]`. Where each of them must begin, from the left edge.
  @Test(
    arguments: [
      ([0, 0], [54, 54, 402, 402, 750]), ([1920, 0], [1542, 1542, 1194, 1194, 846]),
      ([960, 0], [450, 450, 798, 798, 1146]),
    ] as [(SIMD2<Double>, [Double])])
  func aFullColumnGetsANeighbor(at point: SIMD2<Double>, lefts: [Double]) {
    let zone = PlacementZone(at: point, in: wide)
    var items = (0..<5).map { _ in
      OverlayItem(ItemTemplate(.speed, as: .dial), at: point, in: wide).placed(at: zone)
    }
    for index in items.indices { items[index].row = index }
    let layout = ItemLayout(items, in: wide)
    #expect(items.map { layout.frame(of: $0).low.x } == lefts)
    #expect(items.map { layout.frame(of: $0).low.y } == [54, 402, 54, 402, 54])
    let next = OverlayItem(ItemTemplate(.speed, as: .digits), at: point, in: wide)
    let target = layout.frame(of: items[2]).middle + [0, 20]
    let order = (items + [next]).stacking([next.id], at: target, in: wide)
    #expect(order.sorted { $0.row < $1.row }.map(\.id).firstIndex(of: next.id) == 3)
    let many = (0..<5).flatMap { _ in
      items.map { OverlayItem($0.template, at: point, in: wide).placed(at: zone) }
    }
    let crowd = ItemLayout(many, in: wide)
    for frame in many.map(crowd.frame) { #expect(frame.offset(toFitInto: wide) == .zero) }
  }

  /// `itemsGoBetweenOthers()` fails if the user cannot decide about the order of a stack, if an
  /// item that is dropped where it was is a change, or if items elsewhere come to the front or go
  /// to the back because of it.
  @Test func itemsGoBetweenOthers() {
    let first = drop([.digits, .digits], at: [100, 1079])
    let free = OverlayItem(ItemTemplate(.height, as: .dial), at: [960, 500], in: wide)
    let items = drop([.bar], at: [100, 721], on: first + [free])
    func order(_ items: [OverlayItem]) -> [Int?] {
      let zone = items.filter { $0.mode == .position }.sorted { $0.row < $1.row }.map(\.id)
      return zone.map { id in first.firstIndex { $0.id == id } }
    }
    #expect(order(first) == [1, 0] && order(items) == [1, 0, nil] && items[2] == free)
    let bar = items[3].id
    for (height, expected) in [
      (1060.0, [nil, 1, 0]), (900, [1, nil, 0]), (760, [1, 0, nil]), (721, [1, 0, nil]),
    ] as [(Double, [Int?])] {
      let moved = items.stacking([bar], at: [300, height], in: wide)
      #expect(order(moved) == expected && moved.map(\.id) == items.map(\.id), "\(height)")
      #expect((moved == items) == (height < 800))
    }
    let up = items.stacking([first[1].id], at: [300, 721], in: wide)
    #expect(order(up) == [0, nil, 1] && up[2] == free)
  }

  /// `newItemsTakeEmptyPositions()` fails if a new item is stacked although a position is empty, if
  /// it is put on top of an item that was placed freely, or if the tenth one has no place.
  @Test func newItemsTakeEmptyPositions() {
    var items = [OverlayItem.speedDial]
    for _ in 0..<9 {
      items.append(
        OverlayItem(
          ItemTemplate(.height, as: .digits), beside: items, in: ItemLayout(items, in: wide),
          as: .position))
    }
    let layout = ItemLayout(items, in: wide)
    let zones = items.compactMap(\.zone)
    #expect(zones.count == 9 && Set(zones).count == 8)
    #expect(zones.first == PlacementZone(at: wide, in: wide))
    for (number, item) in items.enumerated() {
      let frame = layout.frame(of: item)
      #expect(
        items.dropFirst(number + 1).allSatisfy { layout.frame(of: $0).overlap(with: frame) == 0 })
    }
  }
}
