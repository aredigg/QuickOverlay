// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import OverlayFoundation
import OverlayModel
import Testing

/// `GaugeSample` is a measurement with a value to show.
///
/// ## Purpose
///
/// The same values appear in the pictures of all styles, so that the styles can be compared.
enum GaugeSample {
  /// `speed` has an icon and one decimal.
  case speed

  /// `heartRate` has a scale that does not begin at zero.
  case heartRate

  /// `height` has a number with four digits.
  case height

  /// `engine` has large numbers on its scale.
  case engine

  /// `power` has an icon.
  case power

  /// `slope` is below zero, and is written in Norwegian.
  case slope

  /// `pace` has minutes and seconds.
  case pace

  /// `direction` has a sign behind the number instead of a unit.
  case direction

  /// `gear` has a single digit and no unit.
  case gear

  /// `battery` has no name.
  case battery

  /// `temperature` has no value.
  case temperature

  /// `german` has a very long name.
  case german

  /// `arabic` has digits of its own.
  case arabic

  /// `hindi` has a wide unit, and marks above the letters.
  case hindi

  /// `subject` is what is measured.
  ///
  /// `GaugeSubject`. With name, unit and scale.
  ///
  /// - Throws: `any Error`. If a scale is refused.
  var subject: GaugeSubject {
    get throws {
      switch self {
      case .speed: try Self.speed("Speed", icon: Self.bolt, decimals: 1)
      case .heartRate:
        GaugeSubject(
          "Heart rate", unit: .beatsPerMinute, scale: try Self.scale(60, 200, 20, 2),
          locale: Self.english)
      case .height:
        GaugeSubject(
          "Height", icon: Self.peak, unit: .meters, scale: try Self.scale(0, 1500, 500, 5),
          locale: Self.english)
      case .engine:
        GaugeSubject(
          "Engine", unit: .revolutionsPerMinute, scale: try Self.scale(0, 8000, 1000, 2),
          locale: Self.english)
      case .power:
        GaugeSubject(
          "Power", icon: Self.bolt, unit: .watts, scale: try Self.scale(0, 400, 100, 4),
          locale: Self.english)
      case .slope:
        GaugeSubject(
          "Stigning", unit: .percent, decimals: 1, scale: try Self.scale(-20, 20, 10, 5),
          locale: Locale(identifier: "nb_NO"))
      case .pace:
        GaugeSubject(
          "Pace", unit: .minutesPerKilometer, scale: try Self.scale(3, 8, 1, 4),
          locale: Self.english)
      case .direction:
        GaugeSubject(
          "Direction", unit: .degrees, scale: try Self.scale(0, 360, 90, 3), locale: Self.english)
      case .gear:
        GaugeSubject(
          "Gear", unit: .unitless, scale: try Self.scale(1, 10, 1, 1), locale: Self.english)
      case .battery:
        GaugeSubject(
          "", unit: .percent, scale: try Self.scale(0, 100, 25, 5), locale: Self.english)
      case .temperature:
        GaugeSubject(
          "Temperature", unit: .celsius, decimals: 1, scale: try Self.scale(-20, 40, 10, 2),
          locale: Self.english)
      case .german: try Self.speed("Durchschnittsgeschwindigkeit in dieser Runde", in: "de_DE")
      case .arabic: try Self.speed("السرعة", in: "ar_EG")
      case .hindi: try Self.speed("गति", in: "hi_IN")
      }
    }
  }

  /// `reading` is what a gauge shows.
  ///
  /// `GaugeReading`. A value in the middle of the scale, or a dash.
  ///
  /// - Throws: `any Error`. If a scale is refused.
  var reading: GaugeReading {
    get throws {
      let (unit, value): (MeasurementUnit, Double?) =
        switch self {
        case .speed: (.kilometersPerHour, 42.7)
        case .heartRate: (.beatsPerMinute, 142)
        case .height: (.meters, 1283)
        case .engine: (.revolutionsPerMinute, 5160)
        case .power: (.watts, 238)
        case .slope: (.percent, -6.4)
        case .pace: (.minutesPerKilometer, 4.75)
        case .direction: (.degrees, 127)
        case .gear: (.unitless, 7)
        case .battery: (.percent, 73)
        case .temperature: (.celsius, nil)
        case .german, .arabic, .hindi: (.kilometersPerHour, 38)
        }
      return try subject.reading(of: value.map(unit.standardValue))
    }
  }

  /// `english` is how most samples are written.
  ///
  /// `Locale`. As in the United States.
  private static let english = Locale(identifier: "en_US")

  /// `bolt` is an icon for speed and power.
  ///
  /// `Outline`. A flash of lightning.
  private static let bolt = Outline(
    corners: [[[8, -50], [-30, 8], [-4, 8], [-10, 50], [30, -12], [4, -12]]])

  /// `peak` is an icon for heights.
  ///
  /// `Outline`. Two mountains.
  private static let peak = Outline(
    corners: [[[-12, -38], [12, 4], [22, -12], [50, 38], [-50, 38]]])

  /// `speed(_:icon:decimals:in:)` creates a subject that shows a speed.
  ///
  /// - Parameters:
  ///   - label: `String`. The name.
  ///   - icon: `Outline?`. The icon, or `nil` if there is none.
  ///   - decimals: `Int`. The number of decimals.
  ///   - region: `String`. Apple's name for the language and region.
  /// - Returns: `GaugeSubject`. With a scale up to 60 km/h.
  /// - Throws: `any Error`. If the scale is refused.
  private static func speed(
    _ label: String, icon: Outline? = nil, decimals: Int = 0, in region: String = "en_US"
  ) throws -> GaugeSubject {
    GaugeSubject(
      label, icon: icon, unit: .kilometersPerHour, decimals: decimals,
      scale: try scale(0, 60, 10, 5), locale: Locale(identifier: region))
  }

  /// `scale(_:_:_:_:)` creates a scale.
  ///
  /// - Parameters:
  ///   - lowest: `Double`. The lower end.
  ///   - highest: `Double`. The upper end.
  ///   - step: `Double`. The distance between two main marks.
  ///   - parts: `Int`. How many parts the small marks make of it.
  /// - Returns: `GaugeScale`. The scale.
  /// - Throws: `any Error`. If the numbers make no sense.
  private static func scale(
    _ lowest: Double, _ highest: Double, _ step: Double, _ parts: Int
  ) throws -> GaugeScale {
    try #require(GaugeScale(from: lowest, to: highest, step: step, parts: parts))
  }
}
