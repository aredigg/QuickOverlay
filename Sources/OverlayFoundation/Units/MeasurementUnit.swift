// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Darwin

/// `MeasurementUnit` is a unit that a value can be shown in, or read from a file in.
///
/// ## Purpose
///
/// All values are stored in standard units, and this type is the only place that converts them.
/// Apple's units are not used for this, because their factors are rounded: 100 km/h comes back as
/// 99.99992 km/h, and gravity is wrong by 0.03 percent.
public enum MeasurementUnit: String, Codable, Sendable, CaseIterable {
  /// `metersPerSecond` is the standard unit of speed.
  case metersPerSecond

  /// `kilometersPerHour` is 1000 meters in an hour.
  case kilometersPerHour

  /// `milesPerHour` is one mile in an hour.
  case milesPerHour

  /// `knots` is one nautical mile in an hour.
  case knots

  /// `feetPerMinute` is used by aircraft for climbing and sinking.
  case feetPerMinute

  /// `metersPerHour` is used by cyclists for climbing.
  case metersPerHour

  /// `minutesPerKilometer` is a pace. A lower number is faster.
  case minutesPerKilometer

  /// `minutesPerMile` is a pace. A lower number is faster.
  case minutesPerMile

  /// `meters` is the standard unit of length.
  case meters

  /// `kilometers` is 1000 meters.
  case kilometers

  /// `millimeters` is a thousandth of a meter.
  case millimeters

  /// `feet` is exactly 0.3048 meters.
  case feet

  /// `miles` is the mile used on land, which is 5280 feet.
  case miles

  /// `nauticalMiles` is exactly 1852 meters.
  case nauticalMiles

  /// `degrees` is one part of 360 of a full turn.
  case degrees

  /// `degreesOfSlope` is the angle between a slope and flat ground.
  case degreesOfSlope

  /// `percent` is one part of a hundred.
  case percent

  /// `degreesPerSecond` is how quickly something turns.
  case degreesPerSecond

  /// `metersPerSecondSquared` is the standard unit of acceleration.
  case metersPerSecondSquared

  /// `standardGravity` is the acceleration of a free fall, also called g.
  case standardGravity

  /// `beatsPerMinute` counts heartbeats.
  case beatsPerMinute

  /// `breathsPerMinute` counts breaths.
  case breathsPerMinute

  /// `revolutionsPerMinute` counts turns of pedals and engines.
  case revolutionsPerMinute

  /// `stepsPerMinute` counts steps.
  case stepsPerMinute

  /// `watts` is the standard unit of power.
  case watts

  /// `kilowatts` is 1000 watts.
  case kilowatts

  /// `horsepower` is 550 foot-pounds per second, as used for engines in English-speaking countries.
  case horsepower

  /// `metricHorsepower` lifts 75 kilograms by one meter per second, as used for engines in Europe.
  case metricHorsepower

  /// `wattsPerKilogram` is power divided by the weight of the body.
  case wattsPerKilogram

  /// `kelvin` is the standard unit of temperature, also used for the color of light.
  case kelvin

  /// `celsius` starts where water freezes.
  case celsius

  /// `fahrenheit` has 180 degrees between the points where water freezes and boils.
  case fahrenheit

  /// `kilopascals` is 1000 pascals.
  case kilopascals

  /// `hectopascals` is 100 pascals, as used for the weather.
  case hectopascals

  /// `bars` is 100,000 pascals.
  case bars

  /// `poundsPerSquareInch` is the weight of one pound on one square inch.
  case poundsPerSquareInch

  /// `inchesOfMercury` is used for the weather in the United States.
  case inchesOfMercury

  /// `liters` is a thousandth of a cubic meter.
  case liters

  /// `gallons` is the gallon of the United States, which is 231 cubic inches.
  case gallons

  /// `imperialGallons` is the gallon of the United Kingdom, which is exactly 4.54609 liters.
  case imperialGallons

  /// `volts` is the standard unit of voltage.
  case volts

  /// `partsOfASecond` is the number below the line in an exposure time, such as 250 in 1/250.
  case partsOfASecond

  /// `microteslas` is a millionth of a tesla.
  case microteslas

  /// `decibels` is stored as it is.
  case decibels

  /// `exposureSteps` is a doubling or halving of light, also called EV. It is stored as it is.
  case exposureSteps

  /// `unitless` is a plain number, such as a number of satellites.
  case unitless

  /// `value(fromStandard:)` converts a stored value to this unit.
  ///
  /// - Parameter standard: `Double`. The value in the standard unit of its quantity.
  /// - Returns: `Double`. The value in this unit. Infinite for the pace of something that stands
  ///   still.
  public func value(fromStandard standard: Double) -> Double {
    switch scale {
    case .linear(let size, let zero): (standard - zero) / size
    case .inverse(let product): product / standard
    case .inclination: atan(standard) / Self.degree
    }
  }

  /// `standardValue(from:)` converts a value in this unit for storage.
  ///
  /// - Parameter value: `Double`. The value in this unit.
  /// - Returns: `Double`. The value in the standard unit of its quantity.
  public func standardValue(from value: Double) -> Double {
    switch scale {
    case .linear(let size, let zero): value * size + zero
    case .inverse(let product): product / value
    case .inclination: tan(value * Self.degree)
    }
  }

  /// `Scale` is the way from a unit to the standard unit.
  ///
  /// ## Purpose
  ///
  /// Lets both directions of a conversion use the same numbers, so that they always fit together.
  private enum Scale {
    /// `linear(size:zero:)` is for units that grow evenly with the standard unit.
    ///
    /// - Parameters:
    ///   - size: `Double`. The size of the unit, in standard units.
    ///   - zero: `Double`. Where the unit has its zero, in standard units.
    case linear(size: Double, zero: Double = 0)

    /// `inverse(product:)` is for units where a lower number means more.
    ///
    /// - Parameter product: `Double`. The value in the unit multiplied by the value in the
    ///   standard unit. Always the same.
    case inverse(product: Double)

    /// `inclination` is for a slope that is shown as an angle.
    case inclination
  }

  /// `scale` tells how this unit is converted.
  ///
  /// `Scale`. Made from the exact definition of the unit where there is one.
  private var scale: Scale {
    switch self {
    case .metersPerSecond, .meters, .metersPerSecondSquared, .watts, .wattsPerKilogram, .kelvin,
      .volts, .decibels, .exposureSteps, .unitless:
      .linear(size: 1)
    case .kilometersPerHour: .linear(size: 1000 / Self.hour)
    case .milesPerHour: .linear(size: Self.mile / Self.hour)
    case .knots: .linear(size: Self.nauticalMile / Self.hour)
    case .feetPerMinute: .linear(size: Self.foot / 60)
    case .metersPerHour: .linear(size: 1 / Self.hour)
    case .minutesPerKilometer: .inverse(product: 1000 / 60)
    case .minutesPerMile: .inverse(product: Self.mile / 60)
    case .kilometers, .kilowatts, .kilopascals: .linear(size: 1000)
    case .millimeters, .liters: .linear(size: 0.001)
    case .feet: .linear(size: Self.foot)
    case .miles: .linear(size: Self.mile)
    case .nauticalMiles: .linear(size: Self.nauticalMile)
    case .degrees, .degreesPerSecond: .linear(size: Self.degree)
    case .degreesOfSlope: .inclination
    case .percent: .linear(size: 0.01)
    case .standardGravity: .linear(size: Self.gravity)
    case .beatsPerMinute, .breathsPerMinute, .revolutionsPerMinute, .stepsPerMinute:
      .linear(size: 1 / 60)
    case .horsepower: .linear(size: 550 * Self.foot * Self.pound * Self.gravity)
    case .metricHorsepower: .linear(size: 75 * Self.gravity)
    case .celsius: .linear(size: 1, zero: 273.15)
    case .fahrenheit: .linear(size: 5 / 9, zero: 459.67 * 5 / 9)
    case .hectopascals: .linear(size: 100)
    case .bars: .linear(size: 100_000)
    case .poundsPerSquareInch: .linear(size: Self.pound * Self.gravity / (Self.inch * Self.inch))
    case .inchesOfMercury: .linear(size: 3386.389)
    case .gallons: .linear(size: 231 * Self.inch * Self.inch * Self.inch)
    case .imperialGallons: .linear(size: 0.00454609)
    case .partsOfASecond: .inverse(product: 1)
    case .microteslas: .linear(size: 0.000_001)
    }
  }

  /// `hour` is the length of an hour.
  ///
  /// `Double`. In seconds.
  private static var hour: Double { 3600 }

  /// `inch` is the length of an inch.
  ///
  /// `Double`. In meters. Exact.
  private static var inch: Double { 0.0254 }

  /// `foot` is the length of a foot.
  ///
  /// `Double`. In meters. Exact.
  private static var foot: Double { 0.3048 }

  /// `mile` is the length of a mile on land.
  ///
  /// `Double`. In meters. Exact.
  private static var mile: Double { 1609.344 }

  /// `nauticalMile` is the length of a mile at sea and in the air.
  ///
  /// `Double`. In meters. Exact.
  private static var nauticalMile: Double { 1852 }

  /// `pound` is the mass of a pound.
  ///
  /// `Double`. In kilograms. Exact.
  private static var pound: Double { 0.45359237 }

  /// `gravity` is the standard acceleration of a free fall.
  ///
  /// `Double`. In meters per second squared. Exact.
  private static var gravity: Double { 9.80665 }

  /// `degree` is the size of a degree.
  ///
  /// `Double`. In radians.
  private static var degree: Double { .pi / 180 }
}
