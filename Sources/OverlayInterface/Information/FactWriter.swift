// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import OverlayFoundation

/// `FactWriter` turns numbers and dates into words.
///
/// ## Purpose
///
/// All fields beside the video write the same things in the same way.
struct FactWriter {
  /// `locale` decides how numbers and dates are written, and which units are used.
  ///
  /// `Locale`. That of the user, except in tests.
  private let locale: Locale

  /// `init(locale:)` creates a writer.
  ///
  /// - Parameter locale: `Locale`. Decides how numbers and dates are written.
  init(locale: Locale) {
    self.locale = locale
  }

  /// `fact(_:_:note:)` puts a line together.
  ///
  /// - Parameters:
  ///   - name: `LocalizedStringResource`. What it is about.
  ///   - value: `String?`. The fact, if it is known.
  ///   - note: `String?`. What should be known about it.
  /// - Returns: `Fact?`. `nil` without a value.
  func fact(_ name: LocalizedStringResource, _ value: String?, note: String? = nil) -> Fact? {
    value.map { Fact(name: String(localized: name), value: $0, note: note) }
  }

  /// `number(_:)` writes how many there are of something.
  ///
  /// - Parameter count: `Int`. A number of things.
  /// - Returns: `String`. As the user writes numbers.
  func number(_ count: Int) -> String { count.formatted(.number.locale(locale)) }

  /// `number(_:decimals:)` writes a number.
  ///
  /// - Parameters:
  ///   - value: `Double`. The number.
  ///   - decimals: `Int`. How many decimals it can have. Zeros at the end are left out.
  /// - Returns: `String`. As the user writes numbers.
  func number(_ value: Double, decimals: Int) -> String {
    value.formatted(.number.precision(.fractionLength(0...decimals)).locale(locale))
  }

  /// `code(_:)` writes a number that is rather a name, such as ISO 6400.
  ///
  /// - Parameter value: `Double`. The number.
  /// - Returns: `String`. Without anything between the thousands.
  func code(_ value: Double) -> String { value.formatted(.number.grouping(.never).locale(locale)) }

  /// `share(_:)` writes a part of something in percent.
  ///
  /// - Parameter value: `Double`. From 0 to 1.
  /// - Returns: `String`. Rounded down, so that only everything is 100 %.
  func share(_ value: Double) -> String {
    value.formatted(
      .percent.precision(.fractionLength(0)).rounded(rule: .down).locale(locale))
  }

  /// `text(_:_:decimals:)` writes a measured value with its unit.
  ///
  /// - Parameters:
  ///   - value: `Double`. In the standard unit.
  ///   - quantity: `Quantity`. What it is. The user has a favorite unit for it.
  ///   - decimals: `Int`. How many decimals there are.
  /// - Returns: `String?`. `nil` if it cannot be written in this unit.
  func text(_ value: Double, _ quantity: Quantity, decimals: Int) -> String? {
    text([value], quantity, decimals: decimals)
  }

  /// `text(_:_:decimals:)` writes several values with one unit.
  ///
  /// - Parameters:
  ///   - values: `[Double]`. In the standard unit.
  ///   - quantity: `Quantity`. What they are. The user has a favorite unit for it.
  ///   - decimals: `Int`. How many decimals there are.
  /// - Returns: `String?`. `nil` if one of them cannot be written in this unit.
  func text(_ values: [Double], _ quantity: Quantity, decimals: Int) -> String? {
    let unit = quantity.preferredUnit(for: locale)
    let formatter = ValueFormatter(unit: unit, decimals: decimals, locale: locale)
    let numbers = values.compactMap(formatter.text)
    guard numbers.count == values.count else { return nil }
    if unit.symbolTouchesNumber {
      return numbers.map { $0 + formatter.symbol }.joined(separator: " · ")
    }
    let text = numbers.joined(separator: " · ")
    return formatter.symbol.isEmpty ? text : "\(text) \(formatter.symbol)"
  }

  /// `text(_:)` writes when something was recorded.
  ///
  /// - Parameter date: `StatedTime`. What a file tells.
  /// - Returns: `String`. The time on the clock of the camera, not on that of this Mac.
  func text(_ date: StatedTime) -> String {
    text(
      date.time, in: TimeZone(secondsFromGMT: Int(date.offset?.components.seconds ?? 0)) ?? .gmt)
  }

  /// `text(_:in:)` writes a date and a time of day.
  ///
  /// - Parameters:
  ///   - time: `ClockTime`. The moment.
  ///   - zone: `TimeZone`. Where the clock hangs.
  /// - Returns: `String`. Without seconds.
  func text(_ time: ClockTime, in zone: TimeZone) -> String {
    time.date.formatted(
      Date.FormatStyle(date: .abbreviated, time: .shortened, locale: locale, timeZone: zone))
  }

  /// `clock(_:in:)` writes a time of day.
  ///
  /// - Parameters:
  ///   - time: `ClockTime`. The moment.
  ///   - zone: `TimeZone`. Where the clock hangs.
  /// - Returns: `String`. With seconds, but without the date.
  func clock(_ time: ClockTime, in zone: TimeZone) -> String {
    time.date.formatted(
      Date.FormatStyle(date: .omitted, time: .standard, locale: locale, timeZone: zone))
  }

  /// `zone(_:)` writes a time zone.
  ///
  /// - Parameter seconds: `Int`. How far it is ahead of UTC.
  /// - Returns: `String?`. Such as "GMT+2". `nil` if it is more than a day.
  func zone(_ seconds: Int) -> String? {
    TimeZone(secondsFromGMT: seconds)?.localizedName(for: .shortStandard, locale: locale)
  }
}
