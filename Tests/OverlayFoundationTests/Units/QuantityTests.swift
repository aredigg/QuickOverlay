// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import OverlayFoundation
import Testing

/// `QuantityTests` guards that every number on the screen is right in every unit.
@Suite struct QuantityTests {
  /// `Example` is one stored value, and what it must be in each unit that the user can choose.
  ///
  /// ## Purpose
  ///
  /// Holds the answer key. It was calculated from the factors printed in NIST Special Publication
  /// 811, appendix B.8, and not from the factors in the code. Units that are only a power of ten,
  /// a part of a minute or a part of an hour were calculated by hand.
  struct Example {
    /// `quantity` is what was measured.
    ///
    /// `Quantity`. Decides which units can be chosen.
    let quantity: Quantity

    /// `stored` is the value as it is stored.
    ///
    /// `Double`. In the standard unit of the quantity.
    let stored: Double

    /// `shown` is the value in each unit.
    ///
    /// `[MeasurementUnit: Double]`. Has all units of the quantity, and no others.
    let shown: [MeasurementUnit: Double]
  }

  /// `examples` has one example for each quantity.
  ///
  /// `[Example]`. In the same order as the quantities.
  static let examples = [
    Example(
      quantity: .speed, stored: 12.5,
      shown: [
        .kilometersPerHour: 45, .milesPerHour: 27.96170365, .knots: 24.29805825,
        .metersPerSecond: 12.5,
      ]),
    Example(
      quantity: .pace, stored: 4,
      shown: [.minutesPerKilometer: 4.166666667, .minutesPerMile: 6.7056]),
    Example(
      quantity: .verticalSpeed, stored: -2.5,
      shown: [.metersPerSecond: -2.5, .feetPerMinute: -492.1259843, .metersPerHour: -9000]),
    Example(
      quantity: .windSpeed, stored: 12.5,
      shown: [
        .metersPerSecond: 12.5, .kilometersPerHour: 45, .knots: 24.29805825,
        .milesPerHour: 27.96170365,
      ]),
    Example(
      quantity: .distance, stored: 42_195,
      shown: [
        .kilometers: 42.195, .miles: 26.21875746, .nauticalMiles: 22.78347732, .meters: 42_195,
        .feet: 138_435.0394,
      ]),
    Example(
      quantity: .height, stored: 8848.86, shown: [.meters: 8848.86, .feet: 29_031.69291]),
    Example(quantity: .focalLength, stored: 0.024, shown: [.millimeters: 24]),
    Example(quantity: .angle, stored: 3, shown: [.degrees: 171.8873634]),
    Example(
      quantity: .slope, stored: 0.12, shown: [.percent: 12, .degreesOfSlope: 6.842773413]),
    Example(quantity: .rotationSpeed, stored: 1.5, shown: [.degreesPerSecond: 85.94368168]),
    Example(
      quantity: .acceleration, stored: 14.7,
      shown: [.standardGravity: 1.498982833, .metersPerSecondSquared: 14.7]),
    Example(quantity: .heartRate, stored: 2.5, shown: [.beatsPerMinute: 150]),
    Example(
      quantity: .cadence, stored: 1.5, shown: [.revolutionsPerMinute: 90, .stepsPerMinute: 90]),
    Example(quantity: .breathingRate, stored: 0.25, shown: [.breathsPerMinute: 15]),
    Example(quantity: .engineSpeed, stored: 110, shown: [.revolutionsPerMinute: 6600]),
    Example(
      quantity: .power, stored: 250,
      shown: [
        .watts: 250, .kilowatts: 0.25, .horsepower: 0.3352555096, .metricHorsepower: 0.3399053812,
      ]),
    Example(quantity: .powerToWeight, stored: 4.2, shown: [.wattsPerKilogram: 4.2]),
    Example(
      quantity: .temperature, stored: 310.15, shown: [.celsius: 37, .fahrenheit: 98.6]),
    Example(quantity: .colorTemperature, stored: 5600, shown: [.kelvin: 5600]),
    Example(
      quantity: .pressure, stored: 220_000,
      shown: [
        .bars: 2.2, .poundsPerSquareInch: 31.90830366, .kilopascals: 220, .hectopascals: 2200,
        .inchesOfMercury: 64.96595636,
      ]),
    Example(
      quantity: .volume, stored: 0.05,
      shown: [.liters: 50, .gallons: 13.20860186, .imperialGallons: 10.99846241]),
    Example(quantity: .voltage, stored: 12.6, shown: [.volts: 12.6]),
    Example(quantity: .share, stored: 0.35, shown: [.percent: 35]),
    Example(quantity: .exposureTime, stored: 0.004, shown: [.partsOfASecond: 250]),
    Example(quantity: .magneticField, stored: 0.000_05, shown: [.microteslas: 50]),
    Example(quantity: .soundLevel, stored: -18.5, shown: [.decibels: -18.5]),
    Example(quantity: .exposureCorrection, stored: -0.7, shown: [.exposureSteps: -0.7]),
    Example(quantity: .number, stored: 2.8, shown: [.unitless: 2.8]),
  ]

  /// `everyUnitGivesThePublishedValue(_:)` fails if a factor is wrong, or if a quantity offers a
  /// unit that it cannot be shown in.
  ///
  /// The tolerance is smaller than the rounding in the factors that Apple's units use.
  ///
  /// - Parameter example: `Example`. A stored value and its answer key.
  @Test(arguments: examples)
  func everyUnitGivesThePublishedValue(_ example: Example) {
    #expect(Set(example.quantity.units) == Set(example.shown.keys))
    for (unit, expected) in example.shown {
      let value = unit.value(fromStandard: example.stored)
      #expect(abs(value - expected) <= abs(expected) * 2e-7, "\(unit)")
    }
  }

  /// `unitsFollowTheRegion(region:units:)` fails if people get units that they do not use, or if
  /// their own choice of units in System Settings is ignored.
  ///
  /// - Parameters:
  ///   - region: `String`. The language and region of the Mac, with the user's own choices.
  ///   - units: `[Quantity: MeasurementUnit]`. What people there expect.
  @Test(
    arguments: [
      (
        "en_US",
        [
          .speed: .milesPerHour, .pace: .minutesPerMile, .verticalSpeed: .feetPerMinute,
          .windSpeed: .milesPerHour, .distance: .miles, .height: .feet, .temperature: .fahrenheit,
          .pressure: .poundsPerSquareInch, .volume: .gallons, .heartRate: .beatsPerMinute,
        ]
      ),
      ("en_GB", [.speed: .milesPerHour, .temperature: .celsius, .volume: .imperialGallons]),
      (
        "nb_NO",
        [
          .speed: .kilometersPerHour, .pace: .minutesPerKilometer, .verticalSpeed: .metersPerSecond,
          .windSpeed: .metersPerSecond, .distance: .kilometers, .height: .meters,
          .temperature: .celsius, .pressure: .bars, .volume: .liters,
        ]
      ),
      ("de_DE", [.windSpeed: .kilometersPerHour]),
      ("sv_SE", [.distance: .kilometers]),
      ("en_US-u-ms-metric", [.speed: .kilometersPerHour, .pace: .minutesPerKilometer]),
      ("nb_NO-u-mu-fahrenhe", [.speed: .kilometersPerHour, .temperature: .fahrenheit]),
    ] as [(String, [Quantity: MeasurementUnit])])
  func unitsFollowTheRegion(region: String, units: [Quantity: MeasurementUnit]) {
    for (quantity, unit) in units {
      #expect(quantity.preferredUnit(for: Locale(identifier: region)) == unit, "\(quantity)")
    }
  }

  /// `everyQuantityHasAnExample()` fails if a quantity is added without an answer key.
  @Test func everyQuantityHasAnExample() {
    #expect(Self.examples.map(\.quantity) == Quantity.allCases)
  }
}
