// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import OverlayFoundation
import OverlayModel
import TestSupport
import Testing
import simd

/// `DialGaugeTests` guards the style with a needle.
@Suite(.usesFonts) struct DialGaugeTests {
  /// `needle(in:)` finds the needle of a dial.
  ///
  /// - Parameter parts: `[PlacedPart]`. Everything that the dial shows.
  /// - Returns: `(from: SIMD2<Double>, to: SIMD2<Double>, width: Double)?`. Its ends and its
  ///   largest width. `nil` if there is none.
  private func needle(
    in parts: [PlacedPart]
  ) -> (from: SIMD2<Double>, to: SIMD2<Double>, width: Double)? {
    for part in parts {
      if case .shape(.needle(let from, let to, let width, _), _) = part.element {
        return (part.transform.place(of: from), part.transform.place(of: to), width)
      }
    }
    return nil
  }

  /// `needlePointsAtTheNumbers()` fails if the needle points at another number than the one that
  /// is shown, for example because one of them is in another unit, or if it turns the wrong way.
  ///
  /// - Throws: `any Error`. If the scale is refused, or if a part is missing.
  @Test func needlePointsAtTheNumbers() throws {
    let typesetter = Typesetter()
    let subject = GaugeSubject(
      "Speed", unit: .kilometersPerHour,
      scale: try #require(GaugeScale(from: 0, to: 60, step: 10, parts: 5)),
      locale: Locale(identifier: "en_US"))
    let dial = DialGauge(of: subject, size: [400, 400], typesetter: typesetter)
    for speed in stride(from: 0.0, through: 60, by: 10) {
      let list = dial.list(for: subject.reading(of: speed / 3.6), with: typesetter)
      let parts = PlacedPart.parts(of: list)
      let texts = parts.filter { $0.text == "\(Int(speed))" }
      let (number, value) = (try #require(texts.first), try #require(texts.last))
      #expect(texts.count == 2 && number.middle.y < value.middle.y)
      let needle = try #require(needle(in: parts))
      let angle = atan2(needle.to.x, -needle.to.y)
      #expect(abs(angle - atan2(number.middle.x, -number.middle.y)) < 0.02, "\(speed)")
      #expect(abs(angle / (speed - 30) - .pi / 45) < 1e-6 || speed == 30, "\(speed)")
    }
  }

  /// `everythingStaysOnTheDial()` fails if a text or the needle sticks out of the round panel,
  /// where it could not be read in front of the video.
  ///
  /// - Throws: `any Error`. If a scale is refused.
  @Test func everythingStaysOnTheDial() throws {
    let typesetter = Typesetter()
    for subject in try GaugeTests.subjects() {
      let dial = DialGauge(of: subject, size: [400, 300], typesetter: typesetter)
      for reading in GaugeTests.readings + [GaugeReading(text: "15", position: 0.125)] {
        let parts = PlacedPart.parts(of: dial.list(for: reading, with: typesetter)).dropFirst()
        let reach = parts.map { part in
          let corner = pointwiseMax(abs(part.low), abs(part.high))
          return (corner * corner).sum().squareRoot()
        }
        #expect(try #require(reach.max()) < 150, "\(subject.label) \(reading.text)")
      }
    }
  }

  /// `needleLeavesTheTextsFree()` fails if the needle can hide the name, the value or the unit.
  ///
  /// - Throws: `any Error`. If a scale is refused, or if there is no needle.
  @Test func needleLeavesTheTextsFree() throws {
    let typesetter = Typesetter()
    for subject in try GaugeTests.subjects() {
      let dial = DialGauge(of: subject, size: [400, 400], typesetter: typesetter)
      for position in stride(from: 0.0, through: 1, by: 0.02) {
        let list = dial.list(
          for: GaugeReading(text: "188.8", position: position), with: typesetter)
        let parts = PlacedPart.parts(of: list)
        let needle = try #require(needle(in: parts))
        let texts = parts.filter { $0.text != nil && abs($0.middle.x) < 40 && $0.middle.y > 0 }
        for share in stride(from: 0.0, through: 1, by: 0.01) {
          let point = needle.from + share * (needle.to - needle.from)
          let covered = texts.contains { text in
            let away = pointwiseMax(text.low - point, point - text.high)
            return away.max() < needle.width / 2
          }
          #expect(!covered, "\(subject.label) \(position)")
        }
      }
    }
  }

  /// `numbersLeaveTheNeedleFree(to:)` fails if large numbers on the scale reach so far inwards that
  /// they hide where the needle points.
  ///
  /// - Parameter highest: `Double`. The upper end of a scale that begins at zero.
  /// - Throws: `any Error`. If the scale is refused.
  @Test(arguments: [8, 12_000, 4_000_000] as [Double])
  func numbersLeaveTheNeedleFree(to highest: Double) throws {
    let typesetter = Typesetter()
    let subject = GaugeSubject(
      "", unit: .unitless,
      scale: try #require(GaugeScale(from: 0, to: highest, step: highest / 4)),
      locale: Locale(identifier: "en_US"))
    let dial = DialGauge(of: subject, size: [400, 400], typesetter: typesetter)
    let list = dial.list(for: GaugeReading(text: "–", position: nil), with: typesetter)
    let numbers = PlacedPart.parts(of: list).filter { $0.text != nil }.dropLast()
    #expect(numbers.count == 5)
    for number in numbers {
      let nearest = pointwiseMax(number.low, pointwiseMin(number.high, .zero))
      #expect(length(nearest) > 80, "\(number.text ?? "")")
    }
  }

  /// `crowdedNumbersAreLeftOut(to:step:parts:shown:)` fails if the numbers on a scale touch each
  /// other, if there are fewer than possible, if those that are left do not stand on round
  /// numbers, or if a mark is left out.
  ///
  /// - Parameters:
  ///   - highest: `Double`. The upper end of a scale that begins at zero.
  ///   - step: `Double`. The distance between two main marks.
  ///   - parts: `Int`. How many parts the small marks make of it.
  ///   - shown: `Double`. The distance between two numbers that must be left.
  /// - Throws: `any Error`. If the scale is refused.
  @Test(arguments: [(200, 50, 5, 50), (200, 10, 1, 50), (100, 5, 2, 10), (100, 1, 1, 10)])
  func crowdedNumbersAreLeftOut(
    to highest: Double, step: Double, parts: Int, shown: Double
  ) throws {
    let typesetter = Typesetter()
    let subject = GaugeSubject(
      "", unit: .unitless,
      scale: try #require(GaugeScale(from: 0, to: highest, step: step, parts: parts)),
      locale: Locale(identifier: "en_US"))
    let dial = DialGauge(of: subject, size: [400, 400], typesetter: typesetter)
    let found = PlacedPart.parts(
      of: dial.list(for: GaugeReading(text: "–", position: nil), with: typesetter))
    let numbers = stride(from: 0, through: highest, by: shown).map { "\(Int($0))" }
    #expect(found.compactMap(\.text) == numbers + ["–"])
    let marks = found.count { if case .shape(.line, _) = $0.element { true } else { false } }
    #expect(marks == Int(highest / step) * parts + 1)
  }
}
