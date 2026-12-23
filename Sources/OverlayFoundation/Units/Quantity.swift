// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

public import Foundation

/// `Quantity` is a kind of thing that can be measured.
///
/// ## Purpose
///
/// Decides which units a value can be shown in, so that nobody can choose to see a speed in degrees.
/// Two quantities with the same standard unit are kept apart when people use different units for
/// them, such as the speed of a car and the speed of the wind.
public enum Quantity: Sendable, CaseIterable {
  /// `speed` is movement along the ground, through the air or through water, in meters per second.
  case speed

  /// `pace` is a speed that is shown as the time for a distance, stored in meters per second.
  case pace

  /// `verticalSpeed` is climbing and sinking, in meters per second. Negative downwards.
  case verticalSpeed

  /// `windSpeed` is the speed of the wind, in meters per second.
  case windSpeed

  /// `distance` is a way that has been traveled or remains, in meters.
  case distance

  /// `height` is altitude, depth, climb and the error of a position, in meters.
  case height

  /// `focalLength` is a property of a lens, in meters.
  case focalLength

  /// `angle` is a direction or a tilt, in radians.
  case angle

  /// `slope` is the climb divided by the distance.
  case slope

  /// `rotationSpeed` is how quickly something turns, in radians per second.
  case rotationSpeed

  /// `acceleration` is also called G-force, in meters per second squared.
  case acceleration

  /// `heartRate` is the number of heartbeats per second.
  case heartRate

  /// `cadence` is the number of steps, or turns of the pedals, per second.
  case cadence

  /// `breathingRate` is the number of breaths per second.
  case breathingRate

  /// `engineSpeed` is the number of turns per second.
  case engineSpeed

  /// `power` is the work of a body or an engine, in watts.
  case power

  /// `powerToWeight` is power divided by the weight of the body, in watts per kilogram.
  case powerToWeight

  /// `temperature` is how warm something is, in kelvin.
  case temperature

  /// `colorTemperature` is the white balance of a camera, in kelvin.
  case colorTemperature

  /// `pressure` is the pressure of air, oil, tires and tanks, in pascals.
  case pressure

  /// `volume` is an amount of fuel, in cubic meters.
  case volume

  /// `voltage` is the state of a battery, in volts.
  case voltage

  /// `share` is a part of a whole, such as throttle, brake, battery and progress, where 1 is all.
  case share

  /// `exposureTime` is how long each picture is exposed, in seconds.
  case exposureTime

  /// `magneticField` is the strength of a magnetic field, in teslas.
  case magneticField

  /// `soundLevel` is how loud something is, in decibels.
  case soundLevel

  /// `exposureCorrection` makes a picture brighter or darker, in steps of light.
  case exposureCorrection

  /// `number` has no unit, such as satellites, gear, sensitivity to light and aperture.
  case number

  /// `units` lists the units that the user can choose between.
  ///
  /// `[MeasurementUnit]`. Never empty. The most common one is first.
  public var units: [MeasurementUnit] {
    switch self {
    case .speed: [.kilometersPerHour, .milesPerHour, .knots, .metersPerSecond]
    case .pace: [.minutesPerKilometer, .minutesPerMile]
    case .verticalSpeed: [.metersPerSecond, .feetPerMinute, .metersPerHour]
    case .windSpeed: [.metersPerSecond, .kilometersPerHour, .knots, .milesPerHour]
    case .distance: [.kilometers, .miles, .nauticalMiles, .meters, .feet]
    case .height: [.meters, .feet]
    case .focalLength: [.millimeters]
    case .angle: [.degrees]
    case .slope: [.percent, .degreesOfSlope]
    case .rotationSpeed: [.degreesPerSecond]
    case .acceleration: [.standardGravity, .metersPerSecondSquared]
    case .heartRate: [.beatsPerMinute]
    case .cadence: [.revolutionsPerMinute, .stepsPerMinute]
    case .breathingRate: [.breathsPerMinute]
    case .engineSpeed: [.revolutionsPerMinute]
    case .power: [.watts, .kilowatts, .horsepower, .metricHorsepower]
    case .powerToWeight: [.wattsPerKilogram]
    case .temperature: [.celsius, .fahrenheit]
    case .colorTemperature: [.kelvin]
    case .pressure:
      [.bars, .poundsPerSquareInch, .kilopascals, .hectopascals, .inchesOfMercury]
    case .volume: [.liters, .gallons, .imperialGallons]
    case .voltage: [.volts]
    case .share: [.percent]
    case .exposureTime: [.partsOfASecond]
    case .magneticField: [.microteslas]
    case .soundLevel: [.decibels]
    case .exposureCorrection: [.exposureSteps]
    case .number: [.unitless]
    }
  }

  /// `preferredUnit(for:)` finds the unit that people in a region expect.
  ///
  /// macOS decides, also when the user has chosen other units in System Settings. A pace follows the
  /// unit for distances, and climbing follows the unit for heights.
  ///
  /// - Parameter locale: `Locale`. The language and region.
  /// - Returns: `MeasurementUnit`. One of `units`. The first one if macOS has no opinion, or prefers
  ///   a unit that the app does not have.
  public func preferredUnit(for locale: Locale) -> MeasurementUnit {
    let preferred: Dimension
    switch self {
    case .speed: preferred = UnitSpeed(forLocale: locale)
    case .windSpeed: preferred = UnitSpeed(forLocale: locale, usage: .wind)
    case .distance: preferred = UnitLength(forLocale: locale, usage: .road)
    case .height: preferred = UnitLength(forLocale: locale)
    case .temperature: preferred = UnitTemperature(forLocale: locale)
    case .pressure: preferred = UnitPressure(forLocale: locale)
    case .volume: preferred = UnitVolume(forLocale: locale)
    case .pace:
      let isInMiles = Quantity.distance.preferredUnit(for: locale) == .miles
      return isInMiles ? .minutesPerMile : .minutesPerKilometer
    case .verticalSpeed:
      let isInFeet = Quantity.height.preferredUnit(for: locale) == .feet
      return isInFeet ? .feetPerMinute : .metersPerSecond
    default: return units[0]
    }
    return units.first { $0.appleUnit == preferred } ?? units[0]
  }
}
