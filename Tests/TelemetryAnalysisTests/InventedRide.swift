// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import OverlayFoundation
import Telemetry
import TestSupport

/// `InventedRide` is a straight way to the north whose length is known.
///
/// ## Purpose
///
/// The receiver trembles and makes mistakes, as a real one does. So the tests can tell how much of
/// this gets into the result.
struct InventedRide {
  /// `rate` is how many readings there are in a second.
  ///
  /// `Int`. As in a real camera, more or less.
  static let rate = 10

  /// `speeds` is how fast the ride really is.
  ///
  /// `[Double]`. In meters per second, one for each second.
  var speeds: [Double]

  /// `mistakes` are positions that are wrong.
  ///
  /// `[Int: Double]`. How many meters too far to the east, for some of the readings.
  var mistakes: [Int: Double] = [:]

  /// `dilutions` tells how badly the satellites are placed.
  ///
  /// `[Int: Double]`. For some of the readings. It is 1.5 for all others.
  var dilutions: [Int: Double] = [:]

  /// `missing` are readings without a position.
  ///
  /// `Range<Int>`. Empty if the receiver always knows where it is.
  var missing = 0..<0

  /// `pause` is how long the camera was switched off in the middle of the ride.
  ///
  /// `Duration`. Zero if it was one recording.
  var pause = Duration.zero

  /// `length` is how far the ride really goes.
  ///
  /// `Double`. In meters.
  var length: Double { speeds.reduce(0, +) }

  /// `measured` is what the receiver writes.
  ///
  /// `[MeasurementKind: MeasurementValues]`. Everything about satellites except heights. It began
  /// at noon.
  var measured: [MeasurementKind: MeasurementValues] {
    var generator = SeededGenerator(seed: 1)
    var (way, moments, known) = (0.0, [SourceTime](), [SourceTime]())
    var (places, fast, fixes) = ([Coordinate](), [Double](), [SatelliteFix]())
    let noon = ClockTime(year: 2024, month: 5, day: 12, hour: 12, minute: 0, second: 0)
    for reading in 0..<speeds.count * Self.rate {
      let moment = SourceTime(nanoseconds: Int64(reading) * 1_000_000_000 / Int64(Self.rate))
      let speed = speeds[reading / Self.rate]
      moments.append(moment)
      fixes.append(missing.contains(reading) ? .none : .full)
      if !missing.contains(reading) {
        let north = way + .random(in: -0.5...0.5, using: &generator)
        let east = (mistakes[reading] ?? 0) + .random(in: -0.5...0.5, using: &generator)
        known.append(moment)
        fast.append(speed)
        places.append(Self.place(north: north, east: east))
      }
      way += speed / Double(Self.rate)
    }
    let dates = known.enumerated().compactMap { number, moment -> ClockTime? in
      let isLate = number > known.count / 2
      let mistake = Duration.seconds(number < 20 ? 3 : 0) + (isLate ? pause : .zero)
      return noon?.advanced(by: .nanoseconds(moment.nanoseconds) + mistake)
    }
    let bad = moments.indices.map { dilutions[$0] ?? 1.5 }
    var measured: [MeasurementKind: MeasurementValues] = [:]
    measured[.place] = Self.series(known, places).map(MeasurementValues.places)
    measured[.groundSpeed] = Self.series(known, fast).map(MeasurementValues.numbers)
    measured[.satelliteTime] = Self.series(known, dates).map(MeasurementValues.dates)
    measured[.satelliteFix] = Self.series(moments, fixes).map(MeasurementValues.fixes)
    measured[.dilution] = Self.series(moments, bad).map(MeasurementValues.numbers)
    return measured
  }

  /// `series(_:_:)` puts times and readings together.
  ///
  /// The type parameter `Value` is what was read.
  ///
  /// - Parameters:
  ///   - moments: `[SourceTime]`. When it was read.
  ///   - values: `[Value]`. What was read.
  /// - Returns: `SampleSeries<Value>?`. `nil` if there is nothing.
  private static func series<Value: Sendable>(
    _ moments: [SourceTime], _ values: [Value]
  ) -> SampleSeries<Value>? {
    moments.isEmpty ? nil : SampleTimes(moments).flatMap { SampleSeries(times: $0, values: values) }
  }

  /// `place(north:east:)` is a place near the start.
  ///
  /// - Parameters:
  ///   - north: `Double`. How many meters it is to the north.
  ///   - east: `Double`. How many meters it is to the east.
  /// - Returns: `Coordinate`. In the middle of the sea at the equator, where a degree of longitude
  ///   has 111,319.49 m and a degree of latitude 110,574.28 m.
  private static func place(north: Double, east: Double) -> Coordinate {
    guard let place = Coordinate(latitude: north / 110_574.28, longitude: east / 111_319.49 - 30)
    else { preconditionFailure("The way is too long.") }
    return place
  }
}
