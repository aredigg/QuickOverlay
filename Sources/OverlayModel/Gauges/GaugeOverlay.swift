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
/// 0, or silence for a sound, so an overlay never has a hole. The number changes less often, because nobody can read it
/// otherwise.
public struct GaugeOverlay: Overlay {
  /// `margin` is how far a gauge stays away from the edges of the picture.
  ///
  /// `Double`. 5 % of the shorter side. Televisions can cut off a little.
  private static let margin = 54.0

  /// `subject` turns a value into what the gauge shows.
  ///
  /// `GaugeSubject`. With the name, the unit and the scale.
  private let subject: GaugeSubject

  /// `values` is what was measured.
  ///
  /// `SampleSeries<Double>?`. In standard units. Its times are those of the video. `nil` if nothing
  /// was measured in the whole recording.
  private let values: SampleSeries<Double>?

  /// `changesPerSecond` is how often the number can change.
  ///
  /// `Int`. At least 1.
  private let changesPerSecond: Int

  /// `gauge` draws.
  ///
  /// `any Gauge`. Everything that stays the same is prepared already.
  private let gauge: any Gauge

  /// `place` is where the middle of the gauge is.
  ///
  /// `SIMD2<Double>`. From the top left corner of the picture.
  private let place: SIMD2<Double>

  /// `init(of:values:changesPerSecond:style:look:size:at:)` puts a gauge on a video.
  ///
  /// - Parameters:
  ///   - subject: `GaugeSubject`. What the gauge shows.
  ///   - values: `SampleSeries<Double>?`. What was measured, in standard units. Its times must be
  ///     those of the video. `nil` if there is nothing.
  ///   - changesPerSecond: `Int`. How often the number can change, in the time of the video. At
  ///     least once. The needle does not depend on it.
  ///   - style: `any Gauge.Type`. How it is shown.
  ///   - look: `GaugeLook`. The colors.
  ///   - size: `SIMD2<Double>`. The width and height that the gauge may use.
  ///   - place: `SIMD2<Double>`. Where its middle is, from the top left corner of the picture.
  public init(
    of subject: GaugeSubject, values: SampleSeries<Double>?, changesPerSecond: Int,
    style: any Gauge.Type,
    look: GaugeLook = .standard, size: SIMD2<Double>, at place: SIMD2<Double>
  ) {
    self.subject = subject
    self.values = values
    self.changesPerSecond = max(1, changesPerSecond)
    self.place = place
    gauge = style.init(of: subject, look: look, size: size, typesetter: Typesetter())
  }

  /// `init(speedIn:space:locale:)` puts a speed dial at the bottom left of a video.
  ///
  /// The dial stays at 0 if no speed was measured. The speed along the ground is shown if the
  /// camera knows it, because that is what the speedometer of a vehicle shows. The scale reaches to
  /// the fastest moment of the whole recording, so it never changes while the video is played. If a
  /// moment was too fast to be true, the needle stays at the end of the scale. The number changes
  /// four times a second.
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
    let size = GaugeStyle.dial.size
    self.init(
      of: ItemTemplate(.speed, as: .dial), in: measured, size: size,
      at: [Self.margin + size.x / 2, space.y - Self.margin - size.y / 2], locale: locale)
  }

  /// `init(of:in:size:at:locale:)` shows an item of the library.
  ///
  /// - Parameters:
  ///   - template: `ItemTemplate`. What is shown, and how.
  ///   - measured: `[MeasurementKind: MeasurementValues]`. What was measured in the recording.
  ///   - size: `SIMD2<Double>`. The width and height that the gauge may use.
  ///   - place: `SIMD2<Double>`. Where its middle is, from the top left corner of the picture.
  ///   - locale: `Locale`. Decides about units, and how numbers are written.
  public init(
    of template: ItemTemplate, in measured: [MeasurementKind: MeasurementValues],
    size: SIMD2<Double>, at place: SIMD2<Double>, locale: Locale
  ) {
    let values = template.measure.values(in: measured)
    self.init(
      of: template.measure.subject(for: values, in: measured, locale: locale), values: values,
      changesPerSecond: template.measure.changesPerSecond, style: template.style.gauge, size: size,
      at: place)
  }

  /// `list(at:with:)` returns the gauge with the value of a moment.
  ///
  /// - Parameters:
  ///   - moment: `VideoTime`. When the picture of the video appears.
  ///   - typesetter: `Typesetter`. Arranges the number.
  /// - Returns: `DisplayList`. The gauge. It shows 0 if nothing was measured at this moment.
  public func list(at moment: VideoTime, with typesetter: Typesetter) -> DisplayList {
    let reading = subject.reading(
      of: value(at: moment), saying: value(at: lastChange(before: moment)))
    let content = gauge.list(for: reading, with: typesetter)
    return DisplayList([
      .group(DisplayGroup(content, transform: DisplayTransform(offset: place)))
    ])
  }

  /// `value(at:)` tells what was measured at a moment.
  ///
  /// - Parameter moment: `VideoTime`. In the whole recording.
  /// - Returns: `Double`. In the standard unit. ``GaugeSubject/rest`` if nothing was measured.
  private func value(at moment: VideoTime) -> Double {
    let value = values?.value(at: SourceTime(moment)) ?? .nan
    return value.isNaN ? subject.rest : value
  }

  /// `lastChange(before:)` tells since when the number has been the same.
  ///
  /// This only depends on the moment, and not on what was shown before. So the number is the same
  /// after a jump, and in an export.
  ///
  /// - Parameter moment: `VideoTime`. In the whole recording.
  /// - Returns: `VideoTime`. At the moment or shortly before it.
  private func lastChange(before moment: VideoTime) -> VideoTime {
    let (second, rate) = (Int64(1_000_000_000), Int64(changesPerSecond))
    let part = moment.nanoseconds % second
    let start = part * rate / second * second / rate
    return VideoTime(nanoseconds: moment.nanoseconds - part + start)
  }
}
