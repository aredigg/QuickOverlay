// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import OverlayFoundation
import OverlayModel
import SwiftUI
import Telemetry

/// `TimelineCurve` is a measurement as a curve over the whole recording.
///
/// ## Purpose
///
/// With a curve, the user finds the fastest moment or a stop at once, without watching the video.
/// Short peaks are never lost, however much time is seen.
struct TimelineCurve: Sendable {
  /// `measure` is what the curve shows.
  ///
  /// `ItemMeasure`. Such as the speed.
  let measure: ItemMeasure

  /// `envelope` knows the limits of every period.
  ///
  /// `Envelope`. Made of all readings.
  private let envelope: Envelope

  /// `range` is what fits into the height.
  ///
  /// `ClosedRange<Double>`. The same as the scale of a gauge, so a mistake of the receiver does not
  /// make everything else flat.
  private let range: ClosedRange<Double>

  /// `init(of:in:)` prepares a curve.
  ///
  /// The result is `nil` if there is no value.
  ///
  /// - Parameters:
  ///   - measure: `ItemMeasure`. What the curve shows.
  ///   - measured: `[MeasurementKind: MeasurementValues]`. What was measured.
  init?(of measure: ItemMeasure, in measured: [MeasurementKind: MeasurementValues]) {
    guard measure.isMeasured(in: measured), let series = measure.values(in: measured),
      let limits = measure.limits(in: measured, settings: ItemSettings(), locale: .current)
    else { return nil }
    envelope = Envelope(series)
    range = limits.lowest...limits.highest
    self.measure = measure
  }

  /// `make(of:in:)` prepares a curve beside the main thread.
  ///
  /// All readings are looked at, and there can be millions.
  ///
  /// - Parameters:
  ///   - measure: `ItemMeasure`. What the curve shows.
  ///   - measured: `[MeasurementKind: MeasurementValues]`. What was measured.
  /// - Returns: `TimelineCurve?`. `nil` if there is no value.
  @concurrent static func make(
    of measure: ItemMeasure, in measured: [MeasurementKind: MeasurementValues]
  ) async -> TimelineCurve? {
    TimelineCurve(of: measure, in: measured)
  }

  /// `columns(for:)` finds the lowest and highest value of each point of the timeline.
  ///
  /// - Parameter scale: `TimelineScale`. What is seen.
  /// - Returns: `[ClosedRange<Double>?]`. From left to right. 0 is the lowest value of the curve,
  ///   and 1 the highest. `nil` where nothing is known.
  func columns(for scale: TimelineScale) -> [ClosedRange<Double>?] {
    let height = range.upperBound - range.lowerBound
    func share(_ value: Double) -> Double { min(max((value - range.lowerBound) / height, 0), 1) }
    return (0..<Int(scale.width.rounded(.up))).map { column in
      let period =
        SourceTime(scale.time(at: Double(column)))...SourceTime(scale.time(at: Double(column + 1)))
      return envelope.range(in: period).map { share($0.lowerBound)...share($0.upperBound) }
    }
  }
}
