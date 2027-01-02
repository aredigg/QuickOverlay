// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import OverlayFoundation
import OverlayModel
import TestSupport
import Testing

/// `BarGaugeTests` guards the style that fills a bar.
@Suite(.usesFonts) struct BarGaugeTests {
  /// `parts(from:to:value:unit:)` draws a bar.
  ///
  /// - Parameters:
  ///   - lowest: `Double`. The lower end of the scale.
  ///   - highest: `Double`. The upper end of the scale.
  ///   - value: `Double`. The value to show.
  ///   - unit: `MeasurementUnit`. What the numbers mean.
  /// - Returns: `(bars: [PlacedPart], texts: [PlacedPart])`. The bar, which lies in front of its
  ///   empty track, and all texts.
  /// - Throws: `any Error`. If the scale is refused.
  private func parts(
    from lowest: Double, to highest: Double, value: Double, unit: MeasurementUnit = .unitless
  ) throws -> (bars: [PlacedPart], texts: [PlacedPart]) {
    let typesetter = Typesetter()
    let subject = GaugeSubject(
      "", unit: unit, scale: try #require(GaugeScale(from: lowest, to: highest, step: 10)),
      locale: Locale(identifier: "en_US"))
    let gauge = BarGauge(of: subject, size: [900, 150], typesetter: typesetter)
    let parts = PlacedPart.parts(of: gauge.list(for: subject.reading(of: value), with: typesetter))
    let bars = parts.filter { part in
      if case .shape(.rectangle, GaugeLook.standard.accent) = part.element { true } else { false }
    }
    return (bars, parts.filter { $0.text != nil })
  }

  /// `barEndsAtTheNumbers()` fails if the bar ends beside the mark of the value.
  ///
  /// The numbers at both ends of the scale are moved inwards, so they are not compared.
  ///
  /// - Throws: `any Error`. If the scale is refused, or if a part is missing.
  @Test func barEndsAtTheNumbers() throws {
    for value in stride(from: 10.0, through: 90, by: 10) {
      let (bars, texts) = try parts(from: 0, to: 100, value: value)
      let number = try #require(texts.first { $0.text == "\(Int(value))" })
      let bar = try #require(bars.first)
      #expect(bars.count == 1 && abs(bar.high.x - number.middle.x) < 1, "\(value)")
    }
  }

  /// `everythingBeginsAtTheSameEdge()` fails if icon, name, bar and unit do not line up.
  ///
  /// The space that belongs to a letter is a little wider than its shape.
  ///
  /// - Throws: `any Error`. If a scale is refused, or if a part is missing.
  @Test func everythingBeginsAtTheSameEdge() throws {
    let typesetter = Typesetter()
    for subject in try GaugeTests.subjects().filter({ !$0.label.isEmpty }) {
      let gauge = BarGauge(of: subject, size: [600, 150], typesetter: typesetter)
      let parts = PlacedPart.parts(
        of: gauge.list(for: GaugeReading(text: "–", position: nil), with: typesetter))
      let bar = try #require(parts.dropFirst().first { $0.high.x - $0.low.x > 400 })
      let above = parts.dropFirst().filter { $0.high.y < 0 }
      let start = try #require(above.map(\.low.x).min())
      let end = try #require(above.map(\.high.x).max())
      #expect(abs(start - bar.low.x) < 3 && abs(end - bar.high.x) < 3, "\(subject.label)")
    }
  }

  /// `aLoudSoundHasALongBar()` fails if the bar gets shorter while the sound gets louder.
  ///
  /// - Throws: `any Error`. If the scale is refused, or if a bar is missing.
  @Test func aLoudSoundHasALongBar() throws {
    for end in [0.0, -10] {
      let lengths = try [-35.0, -15].map { value in
        try parts(from: -45, to: end, value: value, unit: .decibels).bars.map {
          $0.high.x - $0.low.x
        }
      }
      #expect(lengths[0][0] < lengths[1][0], "\(end)")
    }
  }

  /// `barBeginsAtZero(from:to:value:start:end:)` fails if a slope downhill looks like one uphill,
  /// or if a scale that does not have a zero shows no bar.
  ///
  /// - Parameters:
  ///   - lowest: `Double`. The lower end of the scale.
  ///   - highest: `Double`. The upper end of the scale.
  ///   - value: `Double`. The value to show.
  ///   - start: `Double`. Where the bar must begin, from 0 at the left to 1 at the right.
  ///   - end: `Double`. Where the bar must end, in the same way.
  /// - Throws: `any Error`. If the scale is refused, or if the bar is missing.
  @Test(
    arguments: [
      (-20, 20, 10, 0.5, 0.75), (-20, 20, -10, 0.25, 0.5), (60, 200, 130, 0, 0.5),
      (-40, -20, -25, 0.75, 1), (0, 50, 80, 0, 1),
    ] as [(Double, Double, Double, Double, Double)])
  func barBeginsAtZero(
    from lowest: Double, to highest: Double, value: Double, start: Double, end: Double
  ) throws {
    let whole = try #require(try parts(from: 0, to: 100, value: 100).bars.first)
    let bar = try #require(try parts(from: lowest, to: highest, value: value).bars.first)
    let width = whole.high.x - whole.low.x
    #expect(abs((bar.low.x - whole.low.x) / width - start) < 1e-6)
    #expect(abs((bar.high.x - whole.low.x) / width - end) < 1e-6)
  }
}
