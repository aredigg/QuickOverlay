// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import MovieContainer
import OverlayFoundation

/// `ShownSeries` is a measurement from one file, of which a part is shown in a longer recording.
///
/// ## Purpose
///
/// The readings of a file do not start and end exactly with its pictures. A camera stores some of
/// them a little too early or too late, so that they are in the wrong file. And a video that was
/// cut has more readings than it shows. This decides which ones count.
///
/// The type parameter `Value` is the type of the readings.
struct ShownSeries<Value: Sendable> {
  /// `series` holds all readings of the file.
  ///
  /// `SampleSeries<Value>`. With the time of the file.
  private let series: SampleSeries<Value>

  /// `segment` tells which part is shown, and when.
  ///
  /// `TrackSegment`. In the time of the whole recording.
  private let segment: TrackSegment

  /// `isCutAtStart` tells if the video does not show the start of the measurement.
  ///
  /// `Bool`. Then earlier readings do not count.
  private let isCutAtStart: Bool

  /// `isCutAtEnd` tells if the video does not show the end of the measurement.
  ///
  /// `Bool`. Then later readings do not count.
  private let isCutAtEnd: Bool

  /// `init(_:)` describes a part of a file.
  ///
  /// The telemetry of a real recording ends together with its pictures. A few hundredths of a
  /// second can be missing, because programs round the times of a cut. The result is `nil` if the
  /// readings have another type.
  ///
  /// - Parameter piece: `MeasurementValues.Piece`. The readings, and what is shown of them.
  private init?(_ piece: MeasurementValues.Piece) {
    guard let series: SampleSeries<Value> = piece.values.series() else { return nil }
    self.series = series
    segment = piece.segment
    let start = TrackTime(nanoseconds: 0)
    let end = start.advanced(by: piece.length)
    let tolerance = Duration.milliseconds(50)
    isCutAtStart = start.duration(to: segment.track.lowerBound) > tolerance
    isCutAtEnd = segment.track.upperBound.duration(to: end) > tolerance
  }

  /// `join(_:)` puts together what is shown one after the other.
  ///
  /// These values change in steps. Where the video was cut, the last reading is valid.
  ///
  /// - Parameter pieces: `[MeasurementValues.Piece]`. In the order in which they are shown.
  /// - Returns: `SampleSeries<Value>?`. With the time of the whole recording. `nil` if there is no
  ///   reading.
  static func join(_ pieces: [MeasurementValues.Piece]) -> SampleSeries<Value>? {
    join(pieces) { $0.reading(at: $1) }
  }

  /// `join(_:by:)` puts together what is shown one after the other.
  ///
  /// - Parameters:
  ///   - pieces: `[MeasurementValues.Piece]`. In the order in which they are shown.
  ///   - value: `(SampleSeries<Value>, SourceTime) -> Value?`. Tells which value is valid at the
  ///     moment at which the video was cut.
  /// - Returns: `SampleSeries<Value>?`. With the time of the whole recording. `nil` if there is no
  ///   reading.
  private static func join(
    _ pieces: [MeasurementValues.Piece], by value: (SampleSeries<Value>, SourceTime) -> Value?
  ) -> SampleSeries<Value>? {
    let pieces = pieces.compactMap(ShownSeries.init)
    if pieces.count == 1, pieces[0].isWhole { return pieces[0].series }
    var readings = SeriesBuilder<Value>()
    for (index, piece) in pieces.enumerated() {
      let previous = index > 0 ? pieces[index - 1].last : nil
      let next = index + 1 < pieces.count ? pieces[index + 1].first : nil
      piece.add(to: &readings, after: previous, before: next, by: value)
    }
    return readings.series
  }

  /// `isWhole` tells if all readings count, and are shown at their own time.
  ///
  /// `Bool`. `true` for most recordings that are in one file. Nothing must be copied then.
  private var isWhole: Bool {
    let moments = series.times.moments
    return !isCutAtStart && !isCutAtEnd && first?.nanoseconds == moments.first?.nanoseconds
      && last?.nanoseconds == moments.last?.nanoseconds
  }

  /// `add(to:after:before:by:)` adds the readings that count.
  ///
  /// These are all that were made while the part is shown. A few earlier and later ones count too,
  /// as long as the neighbor has none for this time. Otherwise the values at the start and at the
  /// end are calculated, so that everything jumps together with the pictures.
  ///
  /// - Parameters:
  ///   - readings: `inout SeriesBuilder<Value>`. What is shown before this part. Leaves out what is
  ///     not later than that.
  ///   - previous: `VideoTime?`. When the last reading of the part before this one is shown. `nil`
  ///     if this is the first one.
  ///   - next: `VideoTime?`. When the first reading of the next part is shown. `nil` if this is the
  ///     last one.
  ///   - value: `(SampleSeries<Value>, SourceTime) -> Value?`. Tells which value is valid at a
  ///     moment.
  private func add(
    to readings: inout SeriesBuilder<Value>, after previous: VideoTime?, before next: VideoTime?,
    by value: (SampleSeries<Value>, SourceTime) -> Value?
  ) {
    let (start, end) = (segment.video.lowerBound, segment.video.upperBound)
    let previous = previous ?? VideoTime(nanoseconds: .min)
    let next = next ?? VideoTime(nanoseconds: .max)
    let hasEarlier = previous < start && !isCutAtStart
    let hasLater = next > end && !isCutAtEnd
    let moments = series.times.moments
    var places = count(before: segment.track.lowerBound)..<count(before: segment.track.upperBound)
    if hasEarlier {
      places = 0..<places.upperBound
    } else {
      let moment = SourceTime(nanoseconds: segment.track.lowerBound.nanoseconds)
      readings.add(value(series, moment), at: SourceTime(nanoseconds: start.nanoseconds))
    }
    if hasLater {
      let later = moments[places.upperBound...].prefix { time(of: $0) < next }
      places = places.lowerBound..<places.upperBound + later.count
    }
    for place in places {
      let time = time(of: moments[place])
      readings.add(series.values[place], at: SourceTime(nanoseconds: time.nanoseconds))
    }
    if places.upperBound < moments.count {
      let moment = SourceTime(nanoseconds: segment.track.upperBound.nanoseconds)
      let time = SourceTime(nanoseconds: end.nanoseconds).advanced(by: .nanoseconds(-1))
      readings.add(value(series, moment), at: time)
    }
  }

  /// `first` is when the first reading is shown.
  ///
  /// `VideoTime?`. Can be before the part starts. `nil` if there are no readings.
  private var first: VideoTime? { series.times.moments.first.map(time) }

  /// `last` is when the last reading is shown.
  ///
  /// `VideoTime?`. Can be after the part has ended. `nil` if there are no readings.
  private var last: VideoTime? { series.times.moments.last.map(time) }

  /// `time(of:)` tells when a reading is shown.
  ///
  /// - Parameter moment: `SourceTime`. When it was made, in the time of the file.
  /// - Returns: `VideoTime`. In the time of the whole recording.
  private func time(of moment: SourceTime) -> VideoTime {
    segment.videoTime(of: TrackTime(nanoseconds: moment.nanoseconds))
  }

  /// `count(before:)` tells how many readings were made before a moment.
  ///
  /// - Parameter moment: `TrackTime`. A moment in the file.
  /// - Returns: `Int`. The place of the first reading at or after it.
  private func count(before moment: TrackTime) -> Int {
    let last = SourceTime(nanoseconds: moment.nanoseconds).advanced(by: .nanoseconds(-1))
    return series.times.index(at: last).map { $0 + 1 } ?? 0
  }
}

extension ShownSeries where Value: Interpolatable {
  /// `join(_:)` puts together what is shown one after the other.
  ///
  /// Where the video was cut, the value is calculated from the readings on both sides.
  ///
  /// - Parameter pieces: `[MeasurementValues.Piece]`. In the order in which they are shown.
  /// - Returns: `SampleSeries<Value>?`. With the time of the whole recording. `nil` if there is no
  ///   reading.
  static func join(_ pieces: [MeasurementValues.Piece]) -> SampleSeries<Value>? {
    join(pieces) { $0.value(at: $1) }
  }
}
