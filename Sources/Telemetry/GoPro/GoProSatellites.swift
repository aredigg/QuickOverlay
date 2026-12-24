// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import OverlayFoundation

/// `GoProSatellites` collects what the satellite receiver of a camera measured.
///
/// ## Purpose
///
/// GoPro writes two kinds of streams. `GPS5` has place, height and speed in every reading, but
/// the time and the quality only once a second. `GPS9` has everything in every reading. Both give
/// the same measurements here.
///
/// Cameras without satellites repeat the last place that they knew. These readings are left out.
struct GoProSatellites {
  /// `Moments` holds the readings of one measurement while they are collected.
  ///
  /// ## Purpose
  ///
  /// Every reading that is left out changes the times. So each measurement has its own.
  ///
  /// The type parameter `Value` is the type of the readings.
  private struct Moments<Value: Sendable> {
    /// `times` tells when each reading was made.
    ///
    /// `[SourceTime]`. In order.
    private var times: [SourceTime] = []

    /// `values` holds the readings.
    ///
    /// `[Value]`. One for each time.
    private var values: [Value] = []

    /// `add(_:at:)` adds a reading, if there is one.
    ///
    /// - Parameters:
    ///   - value: `Value?`. The reading. `nil` is left out.
    ///   - time: `SourceTime`. When it was made.
    mutating func add(_ value: Value?, at time: SourceTime) {
      guard let value else { return }
      times.append(time)
      values.append(value)
    }

    /// `series` is the finished measurement.
    ///
    /// `SampleSeries<Value>?`. `nil` if nothing was measured.
    var series: SampleSeries<Value>? {
      guard !times.isEmpty else { return nil }
      return SampleTimes(times).flatMap { SampleSeries(times: $0, values: values) }
    }
  }

  /// `heightKind` tells what the heights are measured from.
  ///
  /// `MeasurementKind`. Only newer cameras state that it is the sea level.
  private let heightKind: MeasurementKind

  /// `places` holds latitude and longitude.
  ///
  /// `Moments<Coordinate>`. Only with a fix.
  private var places = Moments<Coordinate>()

  /// `heights` holds the heights.
  ///
  /// `Moments<Double>`. In meters. Only if they were measured, and not assumed.
  private var heights = Moments<Double>()

  /// `groundSpeeds` holds the speeds along the ground.
  ///
  /// `Moments<Double>`. In meters per second. Only with a fix.
  private var groundSpeeds = Moments<Double>()

  /// `spaceSpeeds` holds the speeds in all directions.
  ///
  /// `Moments<Double>`. In meters per second. Only with a fix.
  private var spaceSpeeds = Moments<Double>()

  /// `dates` holds the time from the satellites.
  ///
  /// `Moments<ClockTime>`. Only with a fix. The clock of the camera is used otherwise.
  private var dates = Moments<ClockTime>()

  /// `fixes` tells how well the receiver knew its place.
  ///
  /// `Moments<SatelliteFix>`. Empty if the camera does not tell.
  private var fixes = Moments<SatelliteFix>()

  /// `dilutions` tells how badly the satellites were spread.
  ///
  /// `Moments<Double>`. Without the readings for which the camera states that it does not know.
  private var dilutions = Moments<Double>()

  /// `init(heightKind:)` starts with nothing.
  ///
  /// - Parameter heightKind: `MeasurementKind`. What the heights are measured from.
  init(heightKind: MeasurementKind) {
    self.heightKind = heightKind
  }

  /// `kinds(of:)` tells what a stream measures, without reading its values.
  ///
  /// - Parameter part: `GPMFPayload.Part`. The first piece of the stream.
  /// - Returns: `[MeasurementKind]`. Empty if it does not come from a satellite receiver.
  static func kinds(of part: GPMFPayload.Part) -> [MeasurementKind] {
    guard part.sensor.key == "GPS5" || part.sensor.key == "GPS9" else { return [] }
    var problems: [FileError] = []
    let reference = GPMFStream(part.content, noting: &problems)?.explanation("GPSA")?.text
    return [
      .place, reference == "MSLV" ? .height : .ellipsoidHeight, .groundSpeed, .spaceSpeed,
      .satelliteTime, .satelliteFix, .dilution,
    ]
  }

  /// `measurements` holds what was collected.
  ///
  /// `[MeasurementKind: MeasurementValues]`. Only those that have readings.
  var measurements: [MeasurementKind: MeasurementValues] {
    var measurements: [MeasurementKind: MeasurementValues] = [:]
    measurements[.place] = places.series.map(MeasurementValues.places)
    measurements[heightKind] = heights.series.map(MeasurementValues.numbers)
    measurements[.groundSpeed] = groundSpeeds.series.map(MeasurementValues.numbers)
    measurements[.spaceSpeed] = spaceSpeeds.series.map(MeasurementValues.numbers)
    measurements[.satelliteTime] = dates.series.map(MeasurementValues.dates)
    measurements[.satelliteFix] = fixes.series.map(MeasurementValues.fixes)
    measurements[.dilution] = dilutions.series.map(MeasurementValues.numbers)
    return measurements
  }

  /// `add(_:from:)` adds one second of readings.
  ///
  /// - Parameters:
  ///   - readings: `GoProReadings`. The values with their times.
  ///   - stream: `GPMFStream`. Where they come from. Holds the time and the quality for `GPS5`.
  /// - Throws: `FileError`. `damaged` if there are not enough values in a reading.
  mutating func add(_ readings: GoProReadings, from stream: GPMFStream) throws(FileError) {
    let isComplete = stream.key == "GPS9"
    let columns = readings.columns.map(\.values)
    guard columns.count >= (isComplete ? 9 : 5) else { throw stream.damage() }
    guard let first = readings.times.first else { return }
    let shared = stream.number("GPSF").map(Self.fix)
    if !isComplete {
      fixes.add(shared, at: first)
      dilutions.add(stream.number("GPSP").flatMap(Self.dilution), at: first)
      if shared != SatelliteFix.none { dates.add(stream.explanation("GPSU")?.date, at: first) }
    }
    for (index, time) in readings.times.enumerated() {
      var fix = shared
      if isComplete {
        fix = Self.fix(columns[8][index])
        fixes.add(fix, at: time)
        dilutions.add(Self.dilution(columns[7][index] * 100), at: time)
        if fix != SatelliteFix.none {
          dates.add(Self.date(days: columns[5][index], seconds: columns[6][index]), at: time)
        }
      }
      let (latitude, longitude) = (columns[0][index], columns[1][index])
      guard fix != SatelliteFix.none, latitude != 0 || longitude != 0,
        let place = Coordinate(latitude: latitude, longitude: longitude)
      else { continue }
      places.add(place, at: time)
      if fix != .flat { heights.add(columns[2][index], at: time) }
      groundSpeeds.add(columns[3][index], at: time)
      spaceSpeeds.add(columns[4][index], at: time)
    }
  }

  /// `fix(_:)` reads the quality of a place.
  ///
  /// - Parameter number: `Double`. 0 for none, 2 for a flat one, and 3 for a full one.
  /// - Returns: `SatelliteFix`. `none` for every other number.
  private static func fix(_ number: Double) -> SatelliteFix {
    switch number {
    case 2: .flat
    case 3: .full
    default: .none
    }
  }

  /// `dilution(_:)` reads how badly the satellites were spread.
  ///
  /// - Parameter number: `Double`. In hundredths.
  /// - Returns: `Double?`. `nil` for 9999, which receivers write if they do not know.
  private static func dilution(_ number: Double) -> Double? {
    number > 0 && number.rounded() < 9999 ? number / 100 : nil
  }

  /// `date(days:seconds:)` reads the time of a `GPS9` reading.
  ///
  /// - Parameters:
  ///   - days: `Double`. Since the start of the year 2000, in UTC.
  ///   - seconds: `Double`. Since midnight. Exact to a thousandth.
  /// - Returns: `ClockTime?`. `nil` if there is no such time, or if it is before the year 2000.
  private static func date(days: Double, seconds: Double) -> ClockTime? {
    guard (0..<90_000).contains(days), (0..<86_401).contains(seconds) else { return nil }
    let thousandths = Int64((((days + 10_957) * 86_400 + seconds) * 1000).rounded())
    return ClockTime(count: thousandths, timescale: 1000)
  }
}
