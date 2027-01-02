// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

public import OverlayFoundation
public import Telemetry

/// `RouteSummary` tells in a few numbers what a receiver for satellites has recorded.
///
/// ## Purpose
///
/// The user sees at a glance whether the positions can be used, when and how far they went, and how
/// fast. Mistakes of the receiver are left out, but the numbers are not smoothed.
public struct RouteSummary: Sendable {
  /// `grade` tells how exact the positions are.
  ///
  /// `PositionGrade?`. At least half of the time it was this good or better. `nil` if the receiver
  /// does not tell.
  public let grade: PositionGrade?

  /// `dilution` tells how badly the satellites were spread.
  ///
  /// `Double?`. It was lower for half of the time. `nil` if there was no position for so long, or
  /// if the receiver does not tell.
  public let dilution: Double?

  /// `shareWithFix` tells how often the receiver knew its position.
  ///
  /// `Double?`. From 0 to 1. `nil` if it does not tell.
  public let shareWithFix: Double?

  /// `start` is when the recording began.
  ///
  /// `ClockTime?`. By the clocks of the satellites. `nil` if they were never heard.
  public let start: ClockTime?

  /// `end` is when the recording ended.
  ///
  /// `ClockTime?`. By the clocks of the satellites. `nil` if they were never heard.
  public let end: ClockTime?

  /// `distance` is how far the camera has moved.
  ///
  /// `Double?`. In meters. `nil` if its position was never known.
  public let distance: Double?

  /// `line` is the way on a map.
  ///
  /// `RouteLine?`. `nil` if the position was never known.
  public let line: RouteLine?

  /// `highestSpeed` is the highest speed that was measured and can be true.
  ///
  /// `Double?`. In meters per second. `nil` if no speed was measured.
  public let highestSpeed: Double?

  /// `averageSpeed` is the distance divided by its time.
  ///
  /// `Double?`. In meters per second, with all stops. `nil` without a distance or a time.
  public let averageSpeed: Double?

  /// `kinds` is what must be measured for a summary.
  ///
  /// `Set<MeasurementKind>`. Everything that a receiver tells, except heights.
  public static let kinds: Set<MeasurementKind> = [
    .place, .groundSpeed, .spaceSpeed, .satelliteTime, .satelliteFix, .dilution,
  ]

  /// `init(of:lasting:)` summarizes a recording.
  ///
  /// The result is `nil` if it has neither positions nor a receiver that looked for them.
  ///
  /// - Parameters:
  ///   - measured: `[MeasurementKind: MeasurementValues]`. What was measured. More than
  ///     ``kinds`` does no harm.
  ///   - length: `Duration`. How long the whole recording is.
  public init?(of measured: [MeasurementKind: MeasurementValues], lasting length: Duration) {
    let numbers = { (kind: MeasurementKind) -> SampleSeries<Double>? in
      if case .numbers(let series)? = measured[kind] { series } else { nil }
    }
    var (places, dates) = (SampleSeries<Coordinate>?.none, SampleSeries<ClockTime>?.none)
    var fixes: SampleSeries<SatelliteFix>?
    if case .places(let series)? = measured[.place] { places = series }
    if case .dates(let series)? = measured[.satelliteTime] { dates = series }
    if case .fixes(let series)? = measured[.satelliteFix] { fixes = series }
    guard places != nil || fixes != nil else { return nil }
    let dilutions = numbers(.dilution)
    let usual = Self.usual(dilutions, fixes: fixes)
    grade = usual.map(PositionGrade.init)
    dilution = usual.flatMap { $0.isFinite ? $0 : nil }
    shareWithFix = fixes.map { fixes in
      Double(fixes.values.count { $0 != .none }) / Double(max(1, fixes.values.count))
    }
    start = dates.flatMap { Self.moment(.zero, by: $0, near: $0.values.indices.prefix(60)) }
    end = dates.flatMap { Self.moment(length, by: $0, near: $0.values.indices.suffix(60)) }
    let speeds = numbers(.groundSpeed) ?? numbers(.spaceSpeed)
    highestSpeed = speeds.map { CrediblePeak(of: $0, dilution: dilutions).highest }
    let way = places.map {
      TravelledDistance(along: $0, speeds: numbers(.spaceSpeed) ?? speeds, dilution: dilutions)
    }
    (distance, line) = (way?.meters, way?.line)
    averageSpeed = way.flatMap {
      $0.duration > .zero ? $0.meters / ($0.duration / .seconds(1)) : nil
    }
  }

  /// `usual(_:fixes:)` finds the dilution in the middle of all readings.
  ///
  /// - Parameters:
  ///   - dilutions: `SampleSeries<Double>?`. How badly the satellites were placed.
  ///   - fixes: `SampleSeries<SatelliteFix>?`. Whether there was a position.
  /// - Returns: `Double?`. Infinite if there was no position for more than half of the time. `nil`
  ///   if the receiver tells nothing about it.
  private static func usual(
    _ dilutions: SampleSeries<Double>?, fixes: SampleSeries<SatelliteFix>?
  ) -> Double? {
    guard let dilutions else { return nil }
    let values =
      fixes.map { fixes in
        zip(fixes.times.moments, fixes.values).map { moment, fix in
          fix == .none ? .infinity : dilutions.reading(at: moment) ?? .infinity
        }
      } ?? dilutions.values
    return values.isEmpty ? nil : values.sorted()[(values.count - 1) / 2]
  }

  /// `moment(_:by:near:)` tells what the clocks of the satellites showed.
  ///
  /// Single times can be wrong by more than a second, so the middle of many counts.
  ///
  /// - Parameters:
  ///   - moment: `Duration`. The time since the start of the recording.
  ///   - dates: `SampleSeries<ClockTime>`. What the receiver has heard.
  ///   - readings: `Range<Int>`. Which of them count.
  /// - Returns: `ClockTime?`. `nil` if there are none.
  private static func moment(
    _ moment: Duration, by dates: SampleSeries<ClockTime>, near readings: Range<Int>
  ) -> ClockTime? {
    let starts = readings.map {
      dates.values[$0].nanoseconds - dates.times.moments[$0].nanoseconds
    }.sorted()
    return starts.isEmpty
      ? nil : ClockTime(nanoseconds: starts[starts.count / 2]).advanced(by: moment)
  }
}
