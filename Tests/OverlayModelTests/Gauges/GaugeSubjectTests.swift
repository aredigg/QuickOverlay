// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import OverlayFoundation
import Testing

@testable import OverlayModel

/// `GaugeSubjectTests` guards the way from a stored value to what a gauge shows.
@Suite struct GaugeSubjectTests {
  /// `valuesBecomeTextAndPosition(unit:decimals:highest:stored:text:position:)` fails if number and
  /// needle do not say the same, or if a value is not converted to the unit of the scale.
  ///
  /// - Parameters:
  ///   - unit: `MeasurementUnit`. The unit that is shown.
  ///   - decimals: `Int`. The number of decimals.
  ///   - highest: `Double`. The upper end of a scale that begins at zero.
  ///   - stored: `Double`. The value in its standard unit.
  ///   - text: `String`. The number that must be shown.
  ///   - position: `Double`. Where the needle must stand, from 0 to 1.
  /// - Throws: `any Error`. If the scale is refused, or if the needle is missing.
  @Test(
    arguments: [
      (.kilometersPerHour, 1, 60, 10, "36.0", 0.6),
      (.kilometersPerHour, 0, 60, 30, "108", 1),
      (.minutesPerKilometer, 0, 10, 4, "4:10", 0.4166667),
      (.percent, 1, 20, 0.064, "6.4", 0.32),
      (.degrees, 0, 360, .pi / 2, "90°", 0.25),
      (.unitless, 0, 10, 7, "7", 0.7),
    ] as [(MeasurementUnit, Int, Double, Double, String, Double)])
  func valuesBecomeTextAndPosition(
    unit: MeasurementUnit, decimals: Int, highest: Double, stored: Double, text: String,
    position: Double
  ) throws {
    let subject = GaugeSubject(
      "", unit: unit, decimals: decimals,
      scale: try #require(GaugeScale(from: 0, to: highest, step: highest / 4)),
      locale: Locale(identifier: "en_US"))
    let reading = subject.reading(of: stored)
    #expect(reading.text == text)
    #expect(abs(try #require(reading.position) - position) < 1e-6)
  }

  /// `marksHaveEnoughDecimals(unit:highest:step:first:last:)` fails if two marks have the same
  /// number because it was rounded, or if there are decimals that say nothing.
  ///
  /// - Parameters:
  ///   - unit: `MeasurementUnit`. The unit of the scale.
  ///   - highest: `Double`. The upper end of a scale that begins at zero.
  ///   - step: `Double`. The distance between two main marks.
  ///   - first: `String`. The number at the first mark after zero.
  ///   - last: `String`. The number at the last mark.
  /// - Throws: `any Error`. If the scale is refused, or if it has no marks.
  @Test(
    arguments: [
      (.kilometersPerHour, 60, 10, "10", "60"), (.standardGravity, 2, 0.5, "0,5", "2,0"),
      (.unitless, 1, 0.25, "0,25", "1,00"), (.minutesPerKilometer, 2, 0.5, "0:30", "2:00"),
      (.liters, 0.3, 0.1, "0,1", "0,3"), (.unitless, 0.004, 0.0005, "0,0005", "0,0040"),
      (.degrees, 360, 90, "90", "360"),
    ] as [(MeasurementUnit, Double, Double, String, String)])
  func marksHaveEnoughDecimals(
    unit: MeasurementUnit, highest: Double, step: Double, first: String, last: String
  ) throws {
    let subject = GaugeSubject(
      "", unit: unit, scale: try #require(GaugeScale(from: 0, to: highest, step: step)),
      locale: Locale(identifier: "nb_NO"))
    let marks = subject.scale.marks
    #expect(subject.text(at: try #require(marks.dropFirst().first)) == first)
    #expect(subject.text(at: try #require(marks.last)) == last)
  }

  /// `missingValuesAreNotInvented()` fails if a gap in a recording is shown as a number, or if the
  /// pace of somebody who stands still is not shown as the slowest one.
  ///
  /// - Throws: `any Error`. If the scale is refused.
  @Test func missingValuesAreNotInvented() throws {
    let subject = GaugeSubject(
      "", unit: .minutesPerKilometer,
      scale: try #require(GaugeScale(from: 3, to: 10, step: 1)),
      locale: Locale(identifier: "en_US"))
    #expect(subject.reading(of: nil) == GaugeReading(text: "–", position: nil))
    #expect(subject.reading(of: .nan) == GaugeReading(text: "–", position: nil))
    #expect(subject.reading(of: 0) == GaugeReading(text: "–", position: 1))
  }
}
