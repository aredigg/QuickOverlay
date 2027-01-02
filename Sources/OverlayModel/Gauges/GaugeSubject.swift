// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

public import Foundation
public import OverlayFoundation

/// `GaugeSubject` is what a gauge shows, without saying how.
///
/// ## Purpose
///
/// Name, unit, region and range belong to a measurement. They stay the same when the user chooses
/// another style.
public struct GaugeSubject: Sendable {
  /// `label` is the name of what is measured.
  ///
  /// `String`. In the language of the overlay. Empty if no name is shown.
  public let label: String

  /// `icon` is a small drawing that stands for what is measured.
  ///
  /// `Outline?`. `nil` if there is none.
  let icon: Outline?

  /// `scale` is the range that is shown.
  ///
  /// `GaugeScale`. In the unit that is shown.
  let scale: GaugeScale

  /// `symbol` is the short name of the unit.
  ///
  /// `String`. Empty if there is nothing to show beside the number. That is also so for angles,
  /// whose sign is a part of the number.
  let symbol: String

  /// `isNamed` tells if there is an icon or a name to show.
  ///
  /// `Bool`. A gauge has more room for the number if there is not.
  var isNamed: Bool { icon != nil || !label.isEmpty }

  /// `origin` is where a bar begins.
  ///
  /// `Double`. In the unit that is shown. This is 0, except for a sound. 0 decibels are the loudest
  /// sound that can be recorded, so the lower end of the scale is used.
  var origin: Double { unit == .decibels ? scale.lowest : 0 }

  /// `rest` is the value of a gauge while there is nothing to show.
  ///
  /// `Double`. In the standard unit. The value of ``origin``, because 0 kelvins would be −273 °C.
  /// It is 0 in the standard unit if the unit has no finite value there, as for the pace of
  /// somebody who stands still.
  var rest: Double {
    let value = unit.standardValue(from: origin)
    return value.isFinite ? value : 0
  }

  /// `unit` decides what the numbers mean.
  ///
  /// `MeasurementUnit`. The unit that is shown.
  private let unit: MeasurementUnit

  /// `values` writes the value.
  ///
  /// `ValueFormatter`. With as many decimals as the user wants.
  private let values: ValueFormatter

  /// `marks` writes the numbers beside the marks.
  ///
  /// `ValueFormatter`. With as many decimals as the scale needs.
  private let marks: ValueFormatter

  /// `init(_:icon:unit:decimals:scale:locale:)` creates a subject.
  ///
  /// - Parameters:
  ///   - label: `String`. The name, in the language of the overlay. Can be empty.
  ///   - icon: `Outline?`. A drawing around its zero point, in a square with sides of 100. `nil`
  ///     if there is none.
  ///   - unit: `MeasurementUnit`. The unit to show.
  ///   - decimals: `Int`. The number of decimals, from 0. Not used for a pace or an exposure time.
  ///   - scale: `GaugeScale`. The range, in the unit to show. The longest number on it decides how
  ///     much room there is for numbers.
  ///   - locale: `Locale`. Decides how numbers and units are written.
  public init(
    _ label: String, icon: Outline? = nil, unit: MeasurementUnit, decimals: Int = 0,
    scale: GaugeScale, locale: Locale
  ) {
    self.label = label
    self.icon = icon
    self.scale = scale
    self.unit = unit
    values = ValueFormatter(unit: unit, decimals: decimals, locale: locale)
    marks = ValueFormatter(unit: unit, decimals: scale.decimals, locale: locale)
    symbol = unit.symbolTouchesNumber ? "" : values.symbol
  }

  /// `reading(of:saying:)` turns two values of the same measurement into what a gauge shows.
  ///
  /// The needle can then move with every picture, while the number stays for a while.
  ///
  /// - Parameters:
  ///   - value: `Double?`. Where the needle stands, in the standard unit of its quantity. `nil` or
  ///     not a number if it is missing.
  ///   - number: `Double?`. What is written, in the same unit.
  /// - Returns: `GaugeReading`. A dash instead of a number if there is nothing sensible to show.
  func reading(of value: Double?, saying number: Double?) -> GaugeReading {
    GaugeReading(
      text: text(for: number ?? .nan),
      position: scale.position(of: unit.value(fromStandard: value ?? .nan)))
  }

  /// `reading(of:)` turns a value into what a gauge shows.
  ///
  /// - Parameter value: `Double?`. The value in the standard unit of its quantity. `nil` or not a
  ///   number if it is missing.
  /// - Returns: `GaugeReading`. A dash instead of a number if there is nothing sensible to show.
  public func reading(of value: Double?) -> GaugeReading {
    reading(of: value, saying: value)
  }

  /// `text(at:)` writes the number beside a mark.
  ///
  /// - Parameter mark: `GaugeScale.Mark`. A mark on ``scale``.
  /// - Returns: `String`. Without the unit. Empty if there is nothing sensible to show.
  func text(at mark: GaugeScale.Mark) -> String {
    marks.text(for: unit.standardValue(from: mark.value)) ?? ""
  }

  /// `longestNumber(in:with:)` finds out how much room the numbers on the scale need.
  ///
  /// - Parameters:
  ///   - style: `TextStyle`. How the numbers look.
  ///   - typesetter: `Typesetter`. Arranges them.
  /// - Returns: `Double`. The width of the longest one, which is always one of those at the ends.
  func longestNumber(in style: TextStyle, with typesetter: Typesetter) -> Double {
    [scale.lowest, scale.highest].reduce(0) { longest, end in
      let text = text(for: unit.standardValue(from: end))
      return max(longest, typesetter.line(text, style: style).width)
    }
  }

  /// `text(for:)` writes a value.
  ///
  /// - Parameter value: `Double`. The value in the standard unit of its quantity.
  /// - Returns: `String`. The number, or a dash if there is nothing sensible to show.
  private func text(for value: Double) -> String {
    guard let text = values.text(for: value) else { return "–" }
    return unit.symbolTouchesNumber ? text + values.symbol : text
  }
}
