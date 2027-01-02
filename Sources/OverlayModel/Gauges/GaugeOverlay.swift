// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

public import Foundation
public import OverlayFoundation
public import Telemetry

/// `GaugeOverlay` shows on a video what was measured while it was recorded.
///
/// ## Purpose
///
/// Joins a gauge with its values and its place. The needle follows every picture, because the value
/// is calculated for exactly the moment of the picture. Where nothing was measured, the gauge shows
/// 0, so an overlay never has a hole.
public struct GaugeOverlay: Overlay {
  /// `margin` is how far a gauge stays away from the edges of the picture.
  ///
  /// `Double`. 5 % of the shorter side. Televisions can cut off a little.
  private static let margin = 54.0

  /// `side` is how wide and high the space for a dial is.
  ///
  /// `Double`. 30 % of the shorter side. Its numbers can be read, and most of the video stays free.
  private static let side = 324.0

  /// `subject` turns a value into what the gauge shows.
  ///
  /// `GaugeSubject`. With the name, the unit and the scale.
  private let subject: GaugeSubject

  /// `values` is what was measured.
  ///
  /// `SampleSeries<Double>?`. In standard units. Its times are those of the video. `nil` if nothing
  /// was measured in the whole recording.
  private let values: SampleSeries<Double>?

  /// `gauge` draws.
  ///
  /// `any Gauge`. Everything that stays the same is prepared already.
  private let gauge: any Gauge

  /// `place` is where the middle of the gauge is.
  ///
  /// `SIMD2<Double>`. From the top left corner of the picture.
  private let place: SIMD2<Double>

  /// `init(of:values:style:look:size:at:)` puts a gauge on a video.
  ///
  /// - Parameters:
  ///   - subject: `GaugeSubject`. What the gauge shows.
  ///   - values: `SampleSeries<Double>?`. What was measured, in standard units. Its times must be
  ///     those of the video. `nil` if there is nothing.
  ///   - style: `any Gauge.Type`. How it is shown.
  ///   - look: `GaugeLook`. The colors.
  ///   - size: `SIMD2<Double>`. The width and height that the gauge may use.
  ///   - place: `SIMD2<Double>`. Where its middle is, from the top left corner of the picture.
  public init(
    of subject: GaugeSubject, values: SampleSeries<Double>?, style: any Gauge.Type,
    look: GaugeLook = .standard, size: SIMD2<Double>, at place: SIMD2<Double>
  ) {
    self.subject = subject
    self.values = values
    self.place = place
    gauge = style.init(of: subject, look: look, size: size, typesetter: Typesetter())
  }

  /// `init(speedIn:space:locale:)` puts a speed dial at the bottom left of a video.
  ///
  /// The dial stays at 0 if no speed was measured. The speed along the ground is shown if the
  /// camera knows it, because that is what the speedometer of a vehicle shows. The scale reaches to
  /// the fastest moment of the whole recording, so it never changes while the video is played. If a
  /// moment was too fast to be true, the needle stays at the end of the scale.
  ///
  /// - Parameters:
  ///   - measured: `[MeasurementKind: MeasurementValues]`. What was measured in the recording. With
  ///     ``MeasurementKind/dilution``, mistakes are found better.
  ///   - space: `SIMD2<Double>`. The width and height of the picture, in units of 1/1080 of its
  ///     shorter side.
  ///   - locale: `Locale`. Decides between kilometers and miles, and how numbers are written.
  public init(
    speedIn measured: [MeasurementKind: MeasurementValues], space: SIMD2<Double>, locale: Locale
  ) {
    let numbers = { (kind: MeasurementKind) -> SampleSeries<Double>? in
      if case .numbers(let series)? = measured[kind] { series } else { nil }
    }
    let values = numbers(.groundSpeed) ?? numbers(.spaceSpeed)
    let peak = values.map { CrediblePeak(of: $0, dilution: numbers(.dilution)).value } ?? 0
    let unit: MeasurementUnit =
      locale.measurementSystem == .metric ? .kilometersPerHour : .milesPerHour
    let subject = GaugeSubject(
      String(localized: .speed), unit: unit,
      scale: GaugeScale(upTo: unit.value(fromStandard: peak)), locale: locale)
    let distance = Self.margin + Self.side / 2
    self.init(
      of: subject, values: values, style: DialGauge.self, size: [Self.side, Self.side],
      at: [distance, space.y - distance])
  }

  /// `list(at:with:)` returns the gauge with the value of a moment.
  ///
  /// - Parameters:
  ///   - moment: `VideoTime`. When the picture of the video appears.
  ///   - typesetter: `Typesetter`. Arranges the number.
  /// - Returns: `DisplayList`. The gauge. It shows 0 if nothing was measured at this moment.
  public func list(at moment: VideoTime, with typesetter: Typesetter) -> DisplayList {
    let value = values?.value(at: SourceTime(moment)) ?? .nan
    let content = gauge.list(for: subject.reading(of: value.isNaN ? 0 : value), with: typesetter)
    return DisplayList([
      .group(DisplayGroup(content, transform: DisplayTransform(offset: place)))
    ])
  }
}
