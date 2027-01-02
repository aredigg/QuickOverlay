// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

public import Foundation

/// `GaugeStyle` tells how a measurement is shown.
///
/// ## Purpose
///
/// Any measurement can have any style. The name is stored in projects, so it must never change.
public enum GaugeStyle: String, Codable, Sendable, CaseIterable {
  /// `digits` is a number with its name and unit.
  case digits

  /// `dial` is a round scale with a needle.
  case dial

  /// `bar` is a line that gets longer.
  case bar

  /// `name` is what the style is called.
  ///
  /// `LocalizedStringResource`. In the language of the app.
  public var name: LocalizedStringResource {
    switch self {
    case .digits: .styleDigits
    case .dial: .styleDial
    case .bar: .styleBar
    }
  }

  /// `hasScale` tells if it shows more than a number.
  ///
  /// `Bool`. Then the ends of the scale matter.
  public var hasScale: Bool { self != .digits }

  /// `gauge` is the type that draws it.
  ///
  /// `any Gauge.Type`. One for each style.
  var gauge: any Gauge.Type {
    switch self {
    case .digits: DigitGauge.self
    case .dial: DialGauge.self
    case .bar: BarGauge.self
    }
  }

  /// `size` is how large such a gauge is at first.
  ///
  /// `SIMD2<Double>`. Width and height, in units of 1/1080 of the shorter side of the picture.
  public var size: SIMD2<Double> {
    switch self {
    case .digits: [324, 144]
    case .dial: [324, 324]
    case .bar: [432, 144]
    }
  }
}
