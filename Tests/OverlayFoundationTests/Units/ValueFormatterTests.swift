// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import OverlayFoundation
import Testing

/// `ValueFormatterTests` guards that numbers are written the way people expect to read them.
@Suite struct ValueFormatterTests {
  /// `numberAndSymbolFollowTheLanguage(language:unit:stored:number:symbol:)` fails if the region is
  /// ignored, or if a number is shown in the standard unit.
  ///
  /// - Parameters:
  ///   - language: `String`. The language and region of the Mac.
  ///   - unit: `MeasurementUnit`. The unit to show.
  ///   - stored: `Double`. The value in the standard unit.
  ///   - number: `String`. The number with one decimal.
  ///   - symbol: `String`. The name of the unit.
  @Test(
    arguments: [
      ("en_US", .kilometersPerHour, 7.6111, "27.4", "km/h"),
      ("nb_NO", .kilometersPerHour, 7.6111, "27,4", "km/t"),
      ("en_NO", .kilometersPerHour, 7.6111, "27,4", "km/h"),
      ("en_US", .feet, 1234.5, "4,050.2", "ft"),
      ("en_US", .degrees, 1.5, "85.9", "°"),
      ("de_DE", .horsepower, 74_570, "100,0", "hp"),
      ("de_DE", .metricHorsepower, 73_549.875, "100,0", "PS"),
      ("en_US", .beatsPerMinute, 2.4, "144.0", "bpm"),
    ] as [(String, MeasurementUnit, Double, String, String)])
  func numberAndSymbolFollowTheLanguage(
    language: String, unit: MeasurementUnit, stored: Double, number: String, symbol: String
  ) {
    let formatter = ValueFormatter(unit: unit, decimals: 1, locale: Locale(identifier: language))
    #expect(formatter.text(for: stored) == number)
    #expect(formatter.symbol == symbol)
  }

  /// `numbersAreRoundedAsExpected(stored:decimals:text:)` fails if a number close to zero flickers
  /// between "0.0" and "-0.0", or if a half is rounded down.
  ///
  /// - Parameters:
  ///   - stored: `Double`. The value to show.
  ///   - decimals: `Int`. The number of decimals.
  ///   - text: `String`. What must be shown.
  @Test(arguments: [
    (-0.04, 1, "0.0"), (-0.05, 1, "-0.1"), (-0.4, 0, "0"), (12.5, 0, "13"), (-12.5, 0, "-13"),
  ])
  func numbersAreRoundedAsExpected(stored: Double, decimals: Int, text: String) {
    #expect(formatter(.metersPerSecond, decimals: decimals).text(for: stored) == text)
  }

  /// `paceIsWrittenInMinutesAndSeconds(speed:unit:text:)` fails if a pace is shown as a decimal
  /// number, or if 60 seconds do not become a minute.
  ///
  /// - Parameters:
  ///   - speed: `Double`. The speed in meters per second.
  ///   - unit: `MeasurementUnit`. The unit of the pace.
  ///   - text: `String?`. What must be shown. `nil` if there is nothing sensible to show.
  @Test(
    arguments: [
      (4, .minutesPerKilometer, "4:10"), (4, .minutesPerMile, "6:42"),
      (1000 / 239.7, .minutesPerKilometer, "4:00"), (0.1, .minutesPerKilometer, nil),
      (0, .minutesPerKilometer, nil),
    ] as [(Double, MeasurementUnit, String?)])
  func paceIsWrittenInMinutesAndSeconds(speed: Double, unit: MeasurementUnit, text: String?) {
    #expect(formatter(unit, decimals: 0).text(for: speed) == text)
  }

  /// `exposureTimesAreWrittenAsOnCameras(seconds:text:)` fails if photographers cannot recognize
  /// the time.
  ///
  /// - Parameters:
  ///   - seconds: `Double`. The exposure time.
  ///   - text: `String?`. What a camera shows. `nil` if the time is not known.
  @Test(
    arguments: [
      (1 / 250, "1/250"), (1 / 59.94, "1/60"), (1 / 8000, "1/8000"), (0.25, "1/4"), (0.3, "0.3"),
      (0.5, "0.5"), (2, "2"), (0, nil),
    ] as [(Double, String?)])
  func exposureTimesAreWrittenAsOnCameras(seconds: Double, text: String?) {
    #expect(formatter(.partsOfASecond, decimals: 0).text(for: seconds) == text)
  }

  /// `missingValuesHaveNoText(_:)` fails if "NaN" or "∞" can end up in a video.
  ///
  /// - Parameter value: `Double`. Not a number that can be shown.
  @Test(arguments: [Double.nan, .infinity, -.infinity])
  func missingValuesHaveNoText(_ value: Double) {
    #expect(formatter(.meters, decimals: 0).text(for: value) == nil)
  }

  /// `everyUnitHasASymbol()` fails if a unit is added without a name.
  @Test func everyUnitHasASymbol() {
    let nameless = MeasurementUnit.allCases.filter { formatter($0, decimals: 0).symbol.isEmpty }
    #expect(nameless == [.unitless])
  }

  /// `formatter(_:decimals:)` creates a formatter for American English.
  ///
  /// - Parameters:
  ///   - unit: `MeasurementUnit`. The unit to show.
  ///   - decimals: `Int`. The number of decimals.
  /// - Returns: `ValueFormatter`. Independent of the settings of this Mac.
  private func formatter(_ unit: MeasurementUnit, decimals: Int) -> ValueFormatter {
    ValueFormatter(unit: unit, decimals: decimals, locale: Locale(identifier: "en_US"))
  }
}
