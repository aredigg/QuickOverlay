// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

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
