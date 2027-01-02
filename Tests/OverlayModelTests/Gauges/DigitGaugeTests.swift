// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import OverlayModel
import TestSupport
import Testing

/// `DigitGaugeTests` guards the style that shows nothing but a number.
@Suite(.usesFonts) struct DigitGaugeTests {
  /// `lastDigitStays()` fails if a number jumps sideways when it gets one digit more.
  ///
  /// - Throws: `any Error`. If the scale is refused, or if the number is missing.
  @Test func lastDigitStays() throws {
    let typesetter = Typesetter()
    let subject = try #require(try GaugeTests.subjects().first)
    let gauge = DigitGauge(of: subject, size: [360, 170], typesetter: typesetter)
    func end(of text: String) throws -> SIMD2<Double> {
      let list = gauge.list(for: GaugeReading(text: text, position: 0), with: typesetter)
      return try #require(PlacedPart.parts(of: list).first { $0.text == text }?.end)
    }
    let ends = try ["8", "42", "60.0", "188.8"].map(end)
    #expect(ends.allSatisfy { abs($0.x - ends[0].x) < 1e-6 && $0.y == ends[0].y })
  }

  /// `tilesOfTheSameSizeMatch(size:isCentered:)` fails if two tiles of the same size are arranged
  /// differently, only because one of them has no unit or a longer name.
  ///
  /// - Parameters:
  ///   - size: `SIMD2<Double>`. The width and the height of the gauge.
  ///   - isCentered: `Bool`. `true` if the number must be in the middle, and `false` if it must end
  ///     at the right.
  /// - Throws: `any Error`. If a scale is refused, or if a number is missing.
  @Test(
    arguments: [([120, 120], true), ([150, 300], true), ([240, 120], false)]
      as [(SIMD2<Double>, Bool)])
  func tilesOfTheSameSizeMatch(size: SIMD2<Double>, isCentered: Bool) throws {
    let typesetter = Typesetter()
    for subject in try GaugeTests.subjects() {
      let gauge = DigitGauge(of: subject, size: size, typesetter: typesetter)
      let list = gauge.list(for: GaugeReading(text: "7", position: 0), with: typesetter)
      let part = try #require(PlacedPart.parts(of: list).first { $0.text == "7" })
      #expect((abs(part.middle.x) < 0.01) == isCentered, "\(subject.label)")
      #expect(part.high.y > 0 && part.low.y < 0)
    }
  }

  /// `longNumbersAreComplete()` fails if digits of a number that is longer than expected are cut
  /// off, because it would then say something else.
  ///
  /// - Throws: `any Error`. If the scale is refused, or if a number is missing.
  @Test func longNumbersAreComplete() throws {
    let typesetter = Typesetter()
    let subject = try #require(try GaugeTests.subjects().first)
    let gauge = DigitGauge(of: subject, size: [360, 170], typesetter: typesetter)
    func number(_ text: String) throws -> PlacedPart {
      let list = gauge.list(for: GaugeReading(text: text, position: 0), with: typesetter)
      return try #require(PlacedPart.parts(of: list).first { $0.text == text })
    }
    let (short, long) = (try number("60.0"), try number("1,234,567.8"))
    #expect(short.transform.scale == 1)
    #expect(long.transform.scale < 0.6)
    #expect(long.high.x - long.low.x > short.high.x - short.low.x)
  }

  /// `numbersUseTheSpace(size:)` fails if a number is smaller than it needs to be, so that it
  /// cannot be read from a distance.
  ///
  /// A number with a name and a unit must fill nearly the whole width, or a third of the height.
  /// In a narrow space, that is possible only if the unit goes below the number.
  ///
  /// - Parameter size: `SIMD2<Double>`. The width and the height of the gauge.
  /// - Throws: `any Error`. If a scale is refused, or if the number is missing.
  @Test(arguments: [[360, 170], [120, 120], [60, 200], [500, 100]] as [SIMD2<Double>])
  func numbersUseTheSpace(size: SIMD2<Double>) throws {
    let typesetter = Typesetter()
    let subject = try #require(try GaugeTests.subjects().first)
    let gauge = DigitGauge(of: subject, size: size, typesetter: typesetter)
    let list = gauge.list(for: GaugeReading(text: "60.0", position: 0), with: typesetter)
    let part = try #require(PlacedPart.parts(of: list).first { $0.text == "60.0" })
    let shares = (part.high - part.low) / size
    #expect(shares.x > 0.7 || shares.y > 0.33)
  }
}
