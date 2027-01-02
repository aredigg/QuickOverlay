// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import OverlayFoundation
import OverlayModel
import TestSupport
import Testing

/// `GaugeTests` guards what all styles have in common.
@Suite(.usesFonts) struct GaugeTests {
  /// `styles` lists all styles.
  ///
  /// `[any Gauge.Type]`. Every new one belongs here.
  static let styles: [any Gauge.Type] = [DigitGauge.self, DialGauge.self, BarGauge.self]

  /// `sizes` lists spaces of very different shapes.
  ///
  /// `[SIMD2<Double>]`. The width and the height. The cells of a grid can have any shape.
  static let sizes: [SIMD2<Double>] = [
    [380, 380], [360, 170], [640, 150], [120, 120], [90, 400], [1_500, 60], [20, 20],
  ]

  /// `subjects()` creates subjects that are difficult to fit in.
  ///
  /// - Returns: `[GaugeSubject]`. With long names, large numbers, wide units and other scripts,
  ///   and one with nothing but numbers.
  /// - Throws: `any Error`. If a scale is refused.
  static func subjects() throws -> [GaugeSubject] {
    let icon = Outline(corners: [[[0, -40], [50, 40], [-50, 40]]])
    let speed = try #require(GaugeScale(from: 0, to: 60, step: 10, parts: 5))
    let slope = try #require(GaugeScale(from: -20, to: 20, step: 5))
    let engine = try #require(GaugeScale(from: 0, to: 12_000, step: 3_000, parts: 6))
    let small = try #require(GaugeScale(from: 0, to: 8, step: 2))
    return [
      GaugeSubject(
        "Speed", icon: icon, unit: .kilometersPerHour, decimals: 1, scale: speed,
        locale: Locale(identifier: "en_US")),
      GaugeSubject(
        "Durchschnittliche Motordrehzahl in dieser Runde", icon: icon,
        unit: .revolutionsPerMinute, scale: engine, locale: Locale(identifier: "de_DE")),
      GaugeSubject(
        "Windgeschwindigkeit", unit: .metersPerSecond, scale: small,
        locale: Locale(identifier: "de_DE")),
      GaugeSubject(
        "गति", unit: .kilometersPerHour, scale: speed, locale: Locale(identifier: "hi_IN")),
      GaugeSubject(
        "التسارع", unit: .standardGravity, scale: small, locale: Locale(identifier: "ar_EG")),
      GaugeSubject(
        "", icon: icon, unit: .degrees, scale: slope, locale: Locale(identifier: "en_US")),
      GaugeSubject(
        "", unit: .unitless, decimals: 1, scale: slope, locale: Locale(identifier: "nb_NO")),
    ]
  }

  /// `readings` lists what a gauge can be asked to show.
  ///
  /// `[GaugeReading]`. Nothing, ordinary values, and a number that is much too long.
  static let readings = [
    GaugeReading(text: "–", position: nil), GaugeReading(text: "0", position: 0),
    GaugeReading(text: "48", position: 0.37), GaugeReading(text: "188.8", position: 0.81),
    GaugeReading(text: "-1,234,567,890", position: 1),
  ]

  /// `everythingStaysInside(style:size:)` fails if a part of a gauge sticks out of its space,
  /// where it would cover the next item or leave the picture, or if a text disappears because
  /// there is little space.
  ///
  /// - Parameters:
  ///   - style: `any Gauge.Type`. The style.
  ///   - size: `SIMD2<Double>`. The width and height that the gauge may use.
  /// - Throws: `any Error`. If a scale is refused.
  @Test(arguments: styles, sizes) func everythingStaysInside(
    style: any Gauge.Type, size: SIMD2<Double>
  ) throws {
    let typesetter = Typesetter()
    for subject in try Self.subjects() {
      let gauge = style.init(of: subject, look: .standard, size: size, typesetter: typesetter)
      for reading in Self.readings {
        let parts = PlacedPart.parts(of: gauge.list(for: reading, with: typesetter))
        #expect(parts.contains { $0.text == reading.text })
        #expect(subject.label.isEmpty || parts.contains { $0.text == subject.label })
        let outside = parts.filter { part in
          let reach = pointwiseMax(-part.low, part.high)
          return reach.x > size.x / 2 + 1e-6 || reach.y > size.y / 2 + 1e-6
        }
        #expect(outside.isEmpty, "\(subject.label) \(reading.text)")
      }
    }
  }

  /// `textsStayReadable(style:size:)` fails if two texts or an icon lie on top of each other, or if
  /// something else is drawn over them.
  ///
  /// - Parameters:
  ///   - style: `any Gauge.Type`. The style.
  ///   - size: `SIMD2<Double>`. The width and height that the gauge may use.
  /// - Throws: `any Error`. If a scale is refused.
  @Test(arguments: styles, sizes) func textsStayReadable(
    style: any Gauge.Type, size: SIMD2<Double>
  ) throws {
    let typesetter = Typesetter()
    for subject in try Self.subjects() {
      let gauge = style.init(of: subject, look: .standard, size: size, typesetter: typesetter)
      for reading in Self.readings {
        let parts = PlacedPart.parts(of: gauge.list(for: reading, with: typesetter))
        for (number, part) in parts.enumerated() {
          if case .shape = part.element { continue }
          let covers = parts[(number + 1)...].filter(part.touches)
          #expect(covers.isEmpty, "\(subject.label) \(reading.text): \(part.text ?? "icon")")
        }
      }
    }
  }

  /// `scaleHasNumbersOfOneSize(from:to:)` fails if a number gets smaller on the way to an end of
  /// the scale, because too little room was kept for it.
  ///
  /// - Parameters:
  ///   - lowest: `Double`. The lower end of the scale.
  ///   - highest: `Double`. The upper end of the scale.
  /// - Throws: `any Error`. If the scale is refused, or if a number is missing.
  @Test(arguments: [(-1_000, 10), (0, 12_000), (-5, 5)])
  func scaleHasNumbersOfOneSize(from lowest: Double, to highest: Double) throws {
    let typesetter = Typesetter()
    let subject = GaugeSubject(
      "Value", unit: .unitless, decimals: 1,
      scale: try #require(GaugeScale(from: lowest, to: highest, step: highest)),
      locale: Locale(identifier: "en_US"))
    for style in Self.styles {
      for size in Self.sizes {
        let gauge = style.init(of: subject, look: .standard, size: size, typesetter: typesetter)
        for reading in [lowest, highest].map(subject.reading) {
          let parts = PlacedPart.parts(of: gauge.list(for: reading, with: typesetter))
          let number = try #require(parts.last { $0.text == reading.text })
          #expect(number.transform.scale == 1, "\(style) \(size) \(reading.text)")
        }
      }
    }
  }

  /// `anglesHaveOneSign(style:)` fails if the sign for degrees is shown behind the number and once
  /// more as the unit.
  ///
  /// - Parameter style: `any Gauge.Type`. The style.
  /// - Throws: `any Error`. If the scale is refused.
  @Test(arguments: styles) func anglesHaveOneSign(style: any Gauge.Type) throws {
    let typesetter = Typesetter()
    let subject = GaugeSubject(
      "Direction", unit: .degrees,
      scale: try #require(GaugeScale(from: 0, to: 360, step: 90, parts: 3)),
      locale: Locale(identifier: "en_US"))
    let gauge = style.init(of: subject, look: .standard, size: [400, 200], typesetter: typesetter)
    let list = gauge.list(for: subject.reading(of: .pi / 2), with: typesetter)
    let signs = PlacedPart.parts(of: list).compactMap(\.text).filter { $0.contains("°") }
    #expect(signs == ["90°"])
  }

  /// `onlyTheValueMoves(style:)` fails if a name, a unit or a mark moves when the number gets
  /// longer.
  ///
  /// - Parameter style: `any Gauge.Type`. The style.
  /// - Throws: `any Error`. If a scale is refused, or if a number is missing.
  @Test(arguments: styles) func onlyTheValueMoves(style: any Gauge.Type) throws {
    let typesetter = Typesetter()
    for subject in try Self.subjects() {
      let gauge = style.init(
        of: subject, look: .standard, size: [400, 200], typesetter: typesetter)
      func otherParts(for reading: GaugeReading) throws -> [PlacedPart] {
        var parts = PlacedPart.parts(of: gauge.list(for: reading, with: typesetter))
        parts.remove(at: try #require(parts.lastIndex { $0.text == reading.text }))
        return parts
      }
      let lists = try Self.readings.map(otherParts)
      let nothing = lists[0]
      #expect(!nothing.isEmpty)
      for list in lists.dropFirst() {
        #expect(nothing.allSatisfy(list.contains), "\(subject.label)")
      }
    }
  }

  /// `missingValuesHaveNoPosition(style:)` fails if a dial or a bar claims to know a value that is
  /// missing.
  ///
  /// - Parameter style: `any Gauge.Type`. The style.
  /// - Throws: `any Error`. If a scale is refused.
  @Test(arguments: styles) func missingValuesHaveNoPosition(style: any Gauge.Type) throws {
    let typesetter = Typesetter()
    let subject = try #require(try Self.subjects().first)
    let gauge = style.init(of: subject, look: .standard, size: [400, 200], typesetter: typesetter)
    func shapes(at position: Double?) -> Int {
      let list = gauge.list(for: GaugeReading(text: "7", position: position), with: typesetter)
      return PlacedPart.parts(of: list).count { $0.text == nil }
    }
    #expect(style == DigitGauge.self || shapes(at: nil) < shapes(at: 0.5))
    #expect(shapes(at: 0.4) == shapes(at: 0.5))
  }

  /// `gaugesWithoutSizeAreEmpty(style:size:)` fails if something is left of an item that is made
  /// smaller and smaller, or if a missing size draws something somewhere.
  ///
  /// - Parameters:
  ///   - style: `any Gauge.Type`. The style.
  ///   - size: `SIMD2<Double>`. A width and a height that leave no space.
  /// - Throws: `any Error`. If a scale is refused.
  @Test(
    arguments: styles,
    [[0, 0], [100, 0], [0, 100], [-80, -80], [-80, 80], [80, -80], [.nan, 80], [80, .nan]]
      as [SIMD2<Double>])
  func gaugesWithoutSizeAreEmpty(style: any Gauge.Type, size: SIMD2<Double>) throws {
    let typesetter = Typesetter()
    for subject in try Self.subjects() {
      let gauge = style.init(of: subject, look: .standard, size: size, typesetter: typesetter)
      let list = gauge.list(for: GaugeReading(text: "48", position: 0.37), with: typesetter)
      #expect(list.elements.isEmpty)
    }
  }
}
