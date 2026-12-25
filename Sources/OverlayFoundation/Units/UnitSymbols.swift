// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation

extension MeasurementUnit {
  /// `appleUnit` is the same unit in Apple's frameworks.
  ///
  /// `Dimension?`. Used for its name and for the choice of units in a region, never to convert
  /// values. `nil` if Apple does not have the unit, or has another name for it than we need.
  var appleUnit: Dimension? {
    if case .apple(let unit) = name { unit } else { nil }
  }

  /// `symbolTouchesNumber` tells if the short name is written right behind the number.
  ///
  /// `Bool`. `true` for angles, such as 12°. All others stand apart, also in 12 °C.
  public var symbolTouchesNumber: Bool { self == .degrees || self == .degreesOfSlope }

  /// `symbol(for:)` writes the short name of the unit, such as "km/h".
  ///
  /// - Parameter locale: `Locale`. Decides the language of the names that come from Apple. Our own
  ///   names use the language of the app.
  /// - Returns: `String`. Empty for a plain number.
  func symbol(for locale: Locale) -> String {
    switch name {
    case .own(let text): return text
    case .apple(let unit):
      let several = Measurement(value: 10, unit: unit)
      let style = Measurement<Dimension>.FormatStyle(
        width: .abbreviated, locale: locale, usage: .asProvided)
      let text = several.formatted(style.attributed)
      return text.runs.filter { $0.attributes.measurement == .unit }
        .map { String(text[$0.range].characters) }.joined()
    }
  }

  /// `Name` tells who decides what a unit is called.
  ///
  /// ## Purpose
  ///
  /// Apple has translated most units. This type keeps those apart from the ones that we must name.
  private enum Name {
    /// `apple(unit:)` is for units that Apple has translated.
    ///
    /// - Parameter unit: `Dimension`. The unit in Apple's frameworks.
    case apple(unit: Dimension)

    /// `own(text:)` is for units that Apple does not have, or names in a way that does not suit us.
    ///
    /// - Parameter text: `String`. The short name in the language of the app.
    case own(text: String)
  }

  /// `name` is the short name of the unit, or where to find it.
  ///
  /// `Name`. Apple writes "deg" for degrees, and uses the names of both kinds of horsepower for the
  /// same unit, so these have names of our own.
  private var name: Name {
    switch self {
    case .metersPerSecond: .apple(unit: UnitSpeed.metersPerSecond)
    case .kilometersPerHour: .apple(unit: UnitSpeed.kilometersPerHour)
    case .milesPerHour: .apple(unit: UnitSpeed.milesPerHour)
    case .knots: .apple(unit: UnitSpeed.knots)
    case .feetPerMinute: .own(text: String(localized: "ft/min", bundle: #bundle))
    case .metersPerHour: .own(text: String(localized: "m/h", bundle: #bundle))
    case .minutesPerKilometer: .own(text: String(localized: "min/km", bundle: #bundle))
    case .minutesPerMile: .own(text: String(localized: "min/mi", bundle: #bundle))
    case .meters: .apple(unit: UnitLength.meters)
    case .kilometers: .apple(unit: UnitLength.kilometers)
    case .millimeters: .apple(unit: UnitLength.millimeters)
    case .feet: .apple(unit: UnitLength.feet)
    case .miles: .apple(unit: UnitLength.miles)
    case .nauticalMiles: .apple(unit: UnitLength.nauticalMiles)
    case .degrees, .degreesOfSlope: .own(text: String(localized: "°", bundle: #bundle))
    case .percent: .own(text: String(localized: "%", bundle: #bundle))
    case .degreesPerSecond: .own(text: String(localized: "°/s", bundle: #bundle))
    case .metersPerSecondSquared: .apple(unit: UnitAcceleration.metersPerSecondSquared)
    case .standardGravity: .apple(unit: UnitAcceleration.gravity)
    case .beatsPerMinute: .own(text: String(localized: "bpm", bundle: #bundle))
    case .breathsPerMinute: .own(text: String(localized: "br/min", bundle: #bundle))
    case .revolutionsPerMinute: .own(text: String(localized: "rpm", bundle: #bundle))
    case .stepsPerMinute: .own(text: String(localized: "spm", bundle: #bundle))
    case .watts: .apple(unit: UnitPower.watts)
    case .kilowatts: .apple(unit: UnitPower.kilowatts)
    case .horsepower: .own(text: String(localized: "hp", bundle: #bundle))
    case .metricHorsepower: .own(text: String(localized: "PS", bundle: #bundle))
    case .wattsPerKilogram: .own(text: String(localized: "W/kg", bundle: #bundle))
    case .kelvin: .apple(unit: UnitTemperature.kelvin)
    case .celsius: .apple(unit: UnitTemperature.celsius)
    case .fahrenheit: .apple(unit: UnitTemperature.fahrenheit)
    case .kilopascals: .apple(unit: UnitPressure.kilopascals)
    case .hectopascals: .apple(unit: UnitPressure.hectopascals)
    case .bars: .apple(unit: UnitPressure.bars)
    case .poundsPerSquareInch: .apple(unit: UnitPressure.poundsForcePerSquareInch)
    case .inchesOfMercury: .apple(unit: UnitPressure.inchesOfMercury)
    case .liters: .apple(unit: UnitVolume.liters)
    case .gallons: .apple(unit: UnitVolume.gallons)
    case .imperialGallons: .apple(unit: UnitVolume.imperialGallons)
    case .volts: .apple(unit: UnitElectricPotentialDifference.volts)
    case .partsOfASecond: .own(text: String(localized: "s", bundle: #bundle))
    case .microteslas: .own(text: String(localized: "µT", bundle: #bundle))
    case .decibels: .own(text: String(localized: "dB", bundle: #bundle))
    case .exposureSteps: .own(text: String(localized: "EV", bundle: #bundle))
    case .unitless: .own(text: "")
    }
  }
}
