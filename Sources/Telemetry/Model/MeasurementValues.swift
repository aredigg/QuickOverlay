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
}
