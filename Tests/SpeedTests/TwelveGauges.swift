// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import OverlayFoundation
import OverlayModel
import Testing

/// `TwelveGauges` is an overlay with four gauges of each style.
///
/// ## Purpose
///
/// The goals for speed are meant for a busy overlay. This one fills more than half of the picture.
struct TwelveGauges {
  /// `subject` is what all gauges show.
  ///
  /// `GaugeSubject`. A speed with an icon and a decimal. The numbers beside the marks and the small
  /// marks are what takes most time.
  private let subject: GaugeSubject

  /// `gauges` holds the gauges with their places.
  ///
  /// `[(gauge: any Gauge, place: SIMD2<Double>)]`. In a picture with 1920 × 1080 units.
  private let gauges: [(gauge: any Gauge, place: SIMD2<Double>)]

  /// `typesetter` arranges the numbers.
  ///
  /// `Typesetter`. The same for all gauges, as in the app.
  private let typesetter = Typesetter()

  /// `init()` prepares the gauges.
  ///
  /// - Throws: `any Error`. If the scale is refused.
  init() throws {
    let subject = GaugeSubject(
      "Speed", icon: Outline(corners: [[[0, -50], [50, 50], [-50, 50]]]), unit: .kilometersPerHour,
      decimals: 1, scale: try #require(GaugeScale(from: 0, to: 60, step: 10, parts: 5)),
      locale: Locale(identifier: "en_US"))
    self.subject = subject
    let rows: [(style: any Gauge.Type, size: SIMD2<Double>, top: Double)] = [
      (DigitGauge.self, [420, 200], 130), (DialGauge.self, [440, 440], 480),
      (BarGauge.self, [440, 160], 850),
    ]
    let typesetter = typesetter
    gauges = rows.flatMap { row in
      (0..<4).map { column in
        let gauge = row.style.init(
          of: subject, look: .standard, size: row.size, typesetter: typesetter)
        return (gauge, [255 + 470 * Double(column), row.top])
      }
    }
  }

  /// `list(for:)` creates the overlay for one frame.
  ///
  /// - Parameter frame: `Int`. The number of the frame.
  /// - Returns: `DisplayList`. Each gauge shows another value than in the last frame.
  func list(for frame: Int) -> DisplayList {
    DisplayList(
      gauges.enumerated().map { number, item in
        let speed = 8 + 7 * sin(Double(frame) / 30 + Double(number))
        let content = item.gauge.list(for: subject.reading(of: speed), with: typesetter)
        return .group(DisplayGroup(content, transform: DisplayTransform(offset: item.place)))
      })
  }
}
