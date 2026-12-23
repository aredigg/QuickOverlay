// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

public import Foundation

/// `ValueFormatter` writes stored values as text in one unit.
///
/// ## Purpose
///
/// Every overlay item writes numbers in the same way: with exact conversion, in the way of the
/// user's region, and with number and unit apart, so that an item can give them different sizes.
public struct ValueFormatter: Sendable {
  /// `symbol` is the short name of the unit, such as "km/h".
  ///
  /// `String`. Empty for a plain number.
  public let symbol: String

  /// `unit` decides what the number means.
  ///
  /// `MeasurementUnit`. The unit that values are converted to.
  private let unit: MeasurementUnit

  /// `locale` decides digits, separators and signs.
  ///
  /// `Locale`. The language and region of the user.
  private let locale: Locale

  /// `number` writes ordinary numbers.
  ///
  /// `FloatingPointFormatStyle<Double>`. Halves are rounded away from zero.
  private let number: FloatingPointFormatStyle<Double>

  /// `smallest` is the smallest number that is not shown as zero.
  ///
  /// `Double`. Half of the last decimal.
  private let smallest: Double

  /// `init(unit:decimals:locale:)` prepares everything that is the same for all values.
  ///
  /// - Parameters:
  ///   - unit: `MeasurementUnit`. The unit to show.
  ///   - decimals: `Int`. The number of decimals, from 0. Not used for a pace or an exposure time.
  ///   - locale: `Locale`. The language and region of the user.
  public init(unit: MeasurementUnit, decimals: Int, locale: Locale) {
    self.unit = unit
    self.locale = locale
    symbol = unit.symbol(for: locale)
    number = .number.precision(.fractionLength(decimals))
      .rounded(rule: .toNearestOrAwayFromZero).locale(locale)
    smallest = 0.5 * pow(10, -Double(decimals))
  }

  /// `text(for:)` writes a value without its unit.
  ///
  /// - Parameter standard: `Double`. The value in the standard unit of its quantity.
  /// - Returns: `String?`. `nil` if there is nothing sensible to show, such as the pace of somebody
  ///   who stands still. A number that is rounded to zero never has a minus sign.
  public func text(for standard: Double) -> String? {
    let value = unit.value(fromStandard: standard)
    guard value.isFinite else { return nil }
    return switch unit {
    case .minutesPerKilometer, .minutesPerMile: paceText(minutes: value)
    case .partsOfASecond: exposureText(seconds: standard, parts: value)
    default: (value.magnitude < smallest ? 0 : value).formatted(number)
    }
  }

  /// `paceText(minutes:)` writes a pace such as "4:10".
  ///
  /// - Parameter minutes: `Double`. The time for a kilometer or a mile.
  /// - Returns: `String?`. Minutes and seconds. `nil` from 100 minutes, because that is only the
  ///   noise of a receiver that stands still.
  private func paceText(minutes: Double) -> String? {
    guard minutes < 100 else { return nil }
    let pattern = Duration.TimeFormatStyle.Pattern.minuteSecond(
      padMinuteToLength: 1, fractionalSecondsLength: 0,
      roundFractionalSeconds: .toNearestOrAwayFromZero)
    return Duration.seconds(minutes * 60)
      .formatted(Duration.TimeFormatStyle(pattern: pattern, locale: locale))
  }

  /// `exposureText(seconds:parts:)` writes an exposure time as cameras do.
  ///
  /// - Parameters:
  ///   - seconds: `Double`. The exposure time.
  ///   - parts: `Double`. One divided by the exposure time.
  /// - Returns: `String`. A fraction such as "1/250", or a number such as "0.5" from 0.3 seconds.
  private func exposureText(seconds: Double, parts: Double) -> String {
    let isLong = seconds >= 0.3
    let style = FloatingPointFormatStyle<Double>.number.grouping(.never)
      .precision(.fractionLength(0...(isLong ? 1 : 0))).locale(locale)
    return isLong ? seconds.formatted(style) : "1/" + parts.formatted(style)
  }
}
