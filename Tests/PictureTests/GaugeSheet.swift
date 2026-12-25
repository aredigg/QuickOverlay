// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import OverlayModel

/// `GaugeSheet` is a picture that shows one style in many ways.
///
/// ## Purpose
///
/// One look at it tells if the style is good: large and small, with long and missing texts, in
/// several scripts, and in front of a bright and a dark background.
enum GaugeSheet: String, CaseIterable, Sendable {
  /// `digits` shows ``DigitGauge``.
  case digits

  /// `dials` shows ``DialGauge``.
  case dials

  /// `bars` shows ``BarGauge``.
  case bars

  /// `list(with:)` returns everything in the picture.
  ///
  /// - Parameter typesetter: `Typesetter`. Arranges the texts.
  /// - Returns: `DisplayList`. Fills 1920 × 1080 units. The gauges stand in rows in front of a
  ///   landscape.
  /// - Throws: `any Error`. If a scale is refused.
  func list(with typesetter: Typesetter) throws -> DisplayList {
    var list = Landscape.list
    var top = 40.0
    for row in rows {
      var left = 40.0
      for (sample, size) in row {
        let gauge = style.init(
          of: try sample.subject, look: .standard, size: size, typesetter: typesetter)
        let content = gauge.list(for: try sample.reading, with: typesetter)
        let place = DisplayTransform(offset: [left, top] + size / 2)
        list.add(.group(DisplayGroup(content, transform: place)))
        left += size.x + 40
      }
      top += (row.map(\.size.y).max() ?? 0) + 40
    }
    return list
  }

  /// `style` is the style of all gauges in the picture.
  ///
  /// `any Gauge.Type`. Each style has a picture of its own.
  private var style: any Gauge.Type {
    switch self {
    case .digits: DigitGauge.self
    case .dials: DialGauge.self
    case .bars: BarGauge.self
    }
  }

  /// `rows` tells which gauges there are.
  ///
  /// `[[(sample: GaugeSample, size: SIMD2<Double>)]]`. From the top left.
  private var rows: [[(sample: GaugeSample, size: SIMD2<Double>)]] {
    switch self {
    case .digits:
      [
        [(.speed, [360, 170]), (.heartRate, [300, 170]), (.height, [380, 170])],
        [
          (.engine, [280, 120]), (.slope, [240, 120]), (.direction, [240, 120]),
          (.gear, [240, 120]), (.battery, [240, 120]), (.temperature, [260, 120]),
        ],
        [
          (.speed, [120, 120]), (.heartRate, [120, 120]), (.height, [120, 120]),
          (.pace, [120, 120]), (.direction, [120, 120]), (.gear, [120, 120]),
          (.battery, [120, 120]), (.temperature, [120, 120]), (.german, [120, 120]),
          (.arabic, [120, 120]), (.hindi, [120, 120]),
        ],
        [
          (.speed, [160, 240]), (.gear, [240, 240]), (.german, [380, 160]), (.arabic, [300, 160]),
          (.hindi, [380, 160]), (.speed, [90, 60]),
        ],
      ]
    case .dials:
      [
        [
          (.speed, [380, 380]), (.heartRate, [380, 380]), (.engine, [380, 380]),
          (.slope, [380, 380]),
        ],
        [
          (.pace, [240, 240]), (.height, [240, 240]), (.direction, [240, 240]),
          (.temperature, [240, 240]), (.german, [240, 240]), (.arabic, [240, 240]),
        ],
        [
          (.gear, [160, 160]), (.battery, [160, 160]), (.hindi, [160, 160]), (.speed, [120, 120]),
          (.speed, [90, 90]),
        ],
      ]
    case .bars:
      [
        [(.height, [900, 200]), (.speed, [640, 150])],
        [(.heartRate, [480, 130]), (.slope, [480, 130]), (.power, [480, 130])],
        [
          (.battery, [360, 110]), (.temperature, [360, 110]), (.pace, [360, 110]),
          (.gear, [360, 110]),
        ],
        [(.german, [640, 150]), (.arabic, [440, 150]), (.hindi, [440, 150])],
        [(.speed, [1400, 60]), (.speed, [160, 60])],
      ]
    }
  }
}
