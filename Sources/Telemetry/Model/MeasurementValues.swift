// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import MovieContainer
public import OverlayFoundation

/// `MeasurementValues` holds all readings of one measurement.
///
/// ## Purpose
///
/// Places, numbers and dates need different types. This allows to keep all of them in one list,
/// and still to use each one correctly.
public enum MeasurementValues: Sendable {
  /// `numbers(_:)` holds readings that are single numbers.
  ///
  /// `SampleSeries<Double>`. In standard units, such as meters per second.
  case numbers(SampleSeries<Double>)

  /// `places(_:)` holds places on Earth.
  ///
  /// `SampleSeries<Coordinate>`. Only those that were really measured.
  case places(SampleSeries<Coordinate>)

  /// `dates(_:)` holds dates with the time of day.
  ///
  /// `SampleSeries<ClockTime>`. In UTC.
  case dates(SampleSeries<ClockTime>)

  /// `fixes(_:)` tells how well a receiver knew its place.
  ///
  /// `SampleSeries<SatelliteFix>`. Each one is valid until the next.
  case fixes(SampleSeries<SatelliteFix>)

  /// `vectors(_:)` holds readings of three numbers that belong together.
  ///
  /// `SampleSeries<SIMD3<Double>>`. In standard units. Mostly up, right and forward.
  case vectors(SampleSeries<SIMD3<Double>>)

  /// `orientations(_:)` tells how something is turned.
  ///
  /// `SampleSeries<Orientation>`. The three axes are up, right and forward.
  case orientations(SampleSeries<Orientation>)

  /// `states(_:)` holds readings that are either on or off.
  ///
  /// `SampleSeries<Bool>`. Each one is valid until the next.
  case states(SampleSeries<Bool>)

  /// `faces(_:)` holds the faces of each picture.
  ///
  /// `SampleSeries<[Face]>`. The list is empty for a picture without faces.
  case faces(SampleSeries<[Face]>)

  /// `scenes(_:)` tells what each picture seems to show.
  ///
  /// `SampleSeries<[Scene: Double]>`. How likely each one is, from 0 to 1.
  case scenes(SampleSeries<[Scene: Double]>)

  /// `hues(_:)` holds the most frequent colors of each picture.
  ///
  /// `SampleSeries<[Hue]>`. In the order of the camera.
  case hues(SampleSeries<[Hue]>)
}

extension MeasurementValues {
  /// `Piece` is what one sensor has measured in one file, and when a part of it is shown.
  ///
  /// `(values: MeasurementValues, segment: TrackSegment, length: Duration)`. The values have the
  /// time of the file. The segment turns it into the time of the whole recording. The length is
  /// that of all telemetry in the file.
  typealias Piece = (values: MeasurementValues, segment: TrackSegment, length: Duration)

  /// `init(joining:)` puts together what was measured in several parts of a recording.
  ///
  /// The result is `nil` if nothing was measured while the parts are shown.
  ///
  /// - Parameter pieces: `[Piece]`. In the order in which they are shown. All of them have measured
  ///   the same.
  init?(joining pieces: [Piece]) {
    let joined: MeasurementValues? =
      switch pieces.first?.values {
      case .numbers: ShownSeries.join(pieces).map(Self.numbers)
      case .places: ShownSeries.join(pieces).map(Self.places)
      case .dates: ShownSeries.join(pieces).map(Self.dates)
      case .fixes: ShownSeries.join(pieces).map(Self.fixes)
      case .vectors: ShownSeries.join(pieces).map(Self.vectors)
      case .orientations: ShownSeries.join(pieces).map(Self.orientations)
      case .states: ShownSeries.join(pieces).map(Self.states)
      case .faces: ShownSeries.join(pieces).map(Self.faces)
      case .scenes: ShownSeries.join(pieces).map(Self.scenes)
      case .hues: ShownSeries.join(pieces).map(Self.hues)
      case nil: nil
      }
    guard let joined else { return nil }
    self = joined
  }

  /// `series()` hands out the readings.
  ///
  /// The type parameter `Value` is the type of the readings.
  ///
  /// - Returns: `SampleSeries<Value>?`. `nil` if they have another type.
  func series<Value>() -> SampleSeries<Value>? {
    let content: any Sendable =
      switch self {
      case .numbers(let series): series
      case .places(let series): series
      case .dates(let series): series
      case .fixes(let series): series
      case .vectors(let series): series
      case .orientations(let series): series
      case .states(let series): series
      case .faces(let series): series
      case .scenes(let series): series
      case .hues(let series): series
      }
    return content as? SampleSeries<Value>
  }
}
