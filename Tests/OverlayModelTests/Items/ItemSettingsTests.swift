// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import OverlayFoundation
import Telemetry
import TestSupport
import Testing

@testable import OverlayModel

/// `ItemSettingsTests` guards that an item shows what the user has decided, and nothing impossible.
@Suite(.usesFonts) struct ItemSettingsTests {
  /// `wide` is the size of the picture.
  ///
  /// `SIMD2<Double>`. That of a normal video.
  private let wide = SIMD2<Double>(1920, 1080)

  /// `subject(_:for:)` prepares an item for a speed of 10 m/s in Norway.
  ///
  /// - Parameters:
  ///   - measure: `ItemMeasure`. What it shows.
  ///   - change: `(inout ItemSettings) -> Void`. What the user decides.
  /// - Returns: `GaugeSubject`. What a gauge gets.
  /// - Throws: `any Error`. If the readings are refused.
  private func subject(
    _ measure: ItemMeasure = .speed, for change: (inout ItemSettings) -> Void
  ) throws -> GaugeSubject {
    let times = try #require(SampleTimes([SourceTime(nanoseconds: 0)]))
    let series = try #require(SampleSeries(times: times, values: [10.0]))
    var settings = ItemSettings()
    change(&settings)
    return measure.subject(
      for: series, in: [:], settings: settings, locale: Locale(identifier: "nb_NO"))
  }

  /// `theUserDecides()` fails if an item shows another unit, name or number of decimals than the
  /// user has chosen, or if a unit that cannot show a speed is used for it.
  ///
  /// - Throws: `any Error`. If the readings are refused.
  @Test func theUserDecides() throws {
    for (unit, number) in [
      (nil, "36"), (.metersPerSecond, "10"), (.knots, "19"), (.celsius, "36"),
    ] as [(MeasurementUnit?, String)] {
      #expect(try subject { $0.unit = unit }.reading(of: 10).text == number)
    }
    let exact = try subject {
      ($0.unit, $0.decimals) = (.milesPerHour, 2)
    }
    #expect(exact.reading(of: 10).text == "22,37" && exact.label == "Speed" && exact.isNamed)
    #expect(try subject { $0.title = "Fart" }.label == "Fart")
    #expect(try !subject { $0.title = "" }.isNamed)
  }

  /// `theScaleKeepsItsMeaning(unit:lowest:highest:)` fails if a scale is not as long as the user
  /// wants, if it has no number at its ends, or if it means another speed after the user has chosen
  /// another unit.
  ///
  /// The user has asked for a scale from 0 to 57 km/h.
  ///
  /// - Parameters:
  ///   - unit: `MeasurementUnit`. The unit that is chosen afterwards.
  ///   - lowest: `Double`. Where the scale must begin.
  ///   - highest: `Double`. Where it must end.
  /// - Throws: `any Error`. If the readings are refused.
  @Test(
    arguments: [
      (.kilometersPerHour, 0, 60), (.metersPerSecond, 0, 16), (.milesPerHour, 0, 40),
    ] as [(MeasurementUnit, Double, Double)])
  func theScaleKeepsItsMeaning(unit: MeasurementUnit, lowest: Double, highest: Double) throws {
    let limits = try #require(ItemSettings.Limits(57, 0, in: .kilometersPerHour))
    let scale = try subject { ($0.limits, $0.unit) = (limits, unit) }.scale
    #expect(abs(scale.lowest - lowest) < 1e-9 && abs(scale.highest - highest) < 1e-9)
    var settings = ItemSettings()
    (settings.limits, settings.unit) = (limits, unit)
    let seen = ItemMeasure.speed.limits(in: [:], settings: settings, locale: .current)
    #expect(seen == ItemSettings.Limits(lowest, highest, in: unit))
  }

  /// `impossibleSettingsAreRefused()` fails if a damaged project stops the app, because a gauge
  /// gets numbers that it cannot draw.
  @Test func impossibleSettingsAreRefused() {
    let changes: [(inout ItemSettings) -> Void] = [
      { $0.decimals = -1 }, { $0.decimals = 40 }, { $0.changesPerSecond = 0 },
      { $0.changesPerSecond = .max },
    ]
    for change in changes {
      var item = OverlayItem.speedDial
      #expect(item.isPossible)
      change(&item.settings)
      #expect(!item.isPossible)
    }
    for (first, second) in [(5.0, 5.0), (.nan, 5), (0, .infinity), (0, 1e300)] {
      #expect(ItemSettings.Limits(first, second, in: .metersPerSecond) == nil)
    }
  }

  /// `itemsWithOtherSettingsLookDifferent(_:)` fails if two items that show the same look the same
  /// although the user has changed one of them, or if a change is not seen at once.
  ///
  /// - Parameter isFont: `Bool`. `true` if the font is changed, and `false` if it is the name.
  @Test(arguments: [true, false]) func itemsWithOtherSettingsLookDifferent(_ isFont: Bool) {
    let first = OverlayItem(ItemTemplate(.speed, as: .digits), at: [300, 300], in: wide)
    var second = first
    if isFont { second.settings.font = "Futura" } else { second.settings.title = "Fart" }
    let (typesetter, locale) = (Typesetter(), Locale(identifier: "nb_NO"))
    let layout = ItemLayout([first], in: wide)
    func overlay(_ items: [OverlayItem], after earlier: ItemOverlay? = nil) -> ItemOverlay {
      ItemOverlay(items, in: [:], layout: layout, locale: locale, reusing: earlier)
    }
    let old = overlay([first])
    let list = overlay([second], after: old).list(at: VideoTime(nanoseconds: 0), with: typesetter)
    #expect(list != old.list(at: VideoTime(nanoseconds: 0), with: typesetter))
    #expect(
      list == overlay([second]).list(at: VideoTime(nanoseconds: 0), with: typesetter))
  }

  /// `sizesAndStylesKeepThePlace(as:)` fails if an item moves away when its size or style changes,
  /// if it leaves the picture or its cells, or if another style makes it larger or smaller than it
  /// was in comparison.
  ///
  /// - Parameter mode: `PlacementMode`. How the item was placed.
  @Test(arguments: PlacementMode.allCases) func sizesAndStylesKeepThePlace(as mode: PlacementMode) {
    let empty = ItemLayout([], in: wide)
    let new = OverlayItem(ItemTemplate(.speed, as: .dial), at: [960, 540], in: wide)
    let item = new.placed(at: ItemFrame(around: [960, 540], size: new.size), in: empty, as: mode)
    let layout = ItemLayout([item], in: wide)
    for size in [[162, 162], [648, 648], [3000, 3000]] as [SIMD2<Double>] {
      let changed = item.resized(to: size, in: layout)
      let frame = ItemLayout([changed], in: wide).frame(of: changed)
      #expect(changed.mode == mode && frame.offset(toFitInto: wide) == .zero)
      let distance = frame.middle - layout.frame(of: item).middle
      #expect(max(abs(distance.x), abs(distance.y)) <= (mode == .grid ? 60 : 0))
      #expect(changed.size == size || mode == .grid)
    }
    let half = item.resized(to: [162, 162], in: layout)
    let bar = half.styled(as: .bar, in: ItemLayout([half], in: wide))
    #expect(bar.style == .bar && (mode == .grid || bar.size == [216, 72] && bar.zoom == 0.5))
  }

  /// `theFontReachesEveryText(in:)` fails if a part of a gauge keeps the font of macOS, although
  /// the user has chosen another one for the item.
  ///
  /// - Parameter style: `GaugeStyle`. The gauge.
  @Test(arguments: GaugeStyle.allCases) func theFontReachesEveryText(in style: GaugeStyle) {
    var item = OverlayItem(ItemTemplate(.speed, as: style), at: [960, 540], in: wide)
    item.settings.font = "Futura"
    let list = ItemOverlay(
      [item], in: [:], layout: ItemLayout([item], in: wide), locale: Locale(identifier: "nb_NO")
    ).list(at: VideoTime(nanoseconds: 0), with: Typesetter())
    let fonts = PlacedPart.parts(of: list).compactMap { part in
      if case .text(let line, _, _) = part.element { line.style.family ?? "" } else { nil }
    }
    #expect(fonts.count > 1 && fonts.allSatisfy { $0 == "Futura" })
  }
}
