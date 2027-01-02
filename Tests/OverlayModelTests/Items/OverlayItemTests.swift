// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import OverlayFoundation
import Telemetry
import TestSupport
import Testing

@testable import OverlayModel

/// `OverlayItemTests` guards that items are where the user has put them.
@Suite(.usesFonts) struct OverlayItemTests {
  /// `itemsKeepTheirDistance(from:to:)` fails if an item is not where it was dropped, or if it
  /// leaves its edge or the middle when a video has another shape.
  ///
  /// - Parameters:
  ///   - wide: `SIMD2<Double>`. Where the item is dropped on a wide picture.
  ///   - high: `SIMD2<Double>`. Where it must be on a high one.
  @Test(
    arguments: [
      ([300, 200], [300, 200]), ([1700, 900], [860, 1740]), ([960, 540], [540, 960]),
      ([1000, 200], [580, 200]), ([300, 560], [300, 980]), ([1600, 500], [760, 920]),
    ] as [(SIMD2<Double>, SIMD2<Double>)])
  func itemsKeepTheirDistance(from wide: SIMD2<Double>, to high: SIMD2<Double>) {
    let item = OverlayItem(ItemTemplate(.speed, as: .dial), at: wide, in: [1920, 1080])
    #expect(
      item.place.point(in: [1920, 1080]) == wide && item.place.point(in: [1080, 1920]) == high)
  }

  /// `nothingIsCutOff(at:expected:)` fails if an item that is dropped at the edge of the picture is
  /// only partly seen, or not at all.
  ///
  /// - Parameters:
  ///   - point: `SIMD2<Double>`. Where a bar of 432 × 144 is dropped.
  ///   - expected: `SIMD2<Double>`. Where its middle must be.
  @Test(
    arguments: [
      ([0, 0], [216, 72]), ([1920, 1080], [1704, 1008]), ([-500, 540], [216, 540]),
      ([960, 2000], [960, 1008]), ([216, 72], [216, 72]),
    ] as [(SIMD2<Double>, SIMD2<Double>)])
  func nothingIsCutOff(at point: SIMD2<Double>, expected: SIMD2<Double>) {
    let template = ItemTemplate(.height, as: .bar)
    let item = OverlayItem(template, at: point, in: [1920, 1080])
    #expect(item.place.point(in: [1920, 1080]) == expected)
    #expect(
      OverlayItem(template, at: point, in: [200, 100]).place.point(in: [200, 100]) == [100, 50])
  }

  /// `newItemsFindAFreePlace(in:)` fails if a new item hides another one although there is room
  /// elsewhere, if it is too close to the edge, or if the eleventh item has no place at all.
  ///
  /// - Parameter space: `SIMD2<Double>`. The width and height of the picture.
  @Test(arguments: [[1920, 1080], [1080, 1920]] as [SIMD2<Double>])
  func newItemsFindAFreePlace(in space: SIMD2<Double>) {
    var items = [OverlayItem.speedDial]
    for _ in 0..<10 {
      items.append(
        OverlayItem(
          ItemTemplate(.height, as: .digits), beside: items, in: ItemLayout(items, in: space),
          as: .free))
    }
    let places = items.map { $0.place.point(in: space) }
    #expect(places[1] == space - [162, 72] - 54 && places[2] == [216, 126])
    for (first, second) in zip(places.prefix(9), places.dropFirst()) {
      #expect(abs(first.x - second.x) > 243 || abs(first.y - second.y) > 234)
    }
    #expect(Set(places.prefix(9)).count == 9 && Set(items.map(\.id)).count == 11)
    for (item, place) in zip(items, places) {
      #expect((place - item.size / 2).min() >= 54 && (space - place - item.size / 2).min() >= 54)
    }
  }

  /// `everyItemIsDrawnInItsPlace()` fails if items hide each other in the wrong order, if two of
  /// the same kind are at the same place, or if moving one of them changes what it shows.
  ///
  /// - Throws: `any Error`. If the readings are refused.
  @Test func everyItemIsDrawnInItsPlace() throws {
    let moments = try #require(SampleTimes([SourceTime(nanoseconds: 0)]))
    func speeds(_ value: Double) throws -> [MeasurementKind: MeasurementValues] {
      [.groundSpeed: .numbers(try #require(SampleSeries(times: moments, values: [value])))]
    }
    let (space, locale) = (SIMD2<Double>(1920, 1080), Locale(identifier: "nb_NO"))
    let (start, typesetter) = (VideoTime(nanoseconds: 0), Typesetter())
    let templates = [
      ItemTemplate(.speed, as: .dial), ItemTemplate(.speed, as: .bar),
      ItemTemplate(.speed, as: .dial),
    ]
    let places: [SIMD2<Double>] = [[300, 300], [900, 300], [1500, 700]]
    let items = zip(templates, places).map { OverlayItem($0, at: $1, in: space) }
    let overlay = ItemOverlay(
      items, in: try speeds(10), layout: ItemLayout(items, in: space), locale: locale)
    let expected = try zip(templates, places).flatMap { template, place in
      GaugeOverlay(
        of: template, in: try speeds(10), size: template.style.size, at: place, locale: locale
      ).list(at: start, with: typesetter).elements
    }
    #expect(overlay.list(at: start, with: typesetter) == DisplayList(expected))
    let moved = ItemOverlay(
      items.reversed(), in: try speeds(20), layout: ItemLayout(items, in: space), locale: locale,
      reusing: overlay)
    #expect(moved.list(at: start, with: typesetter) == DisplayList(expected.reversed()))
  }
}
