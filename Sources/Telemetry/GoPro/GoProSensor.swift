// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import OverlayFoundation
import simd

/// `GoProSensor` collects the readings of a sensor that writes the same few numbers every time.
///
/// ## Purpose
///
/// Most streams are like this. A table tells what the numbers mean, so a new sensor is a new line
/// and no new code.
///
/// The axes of GoPro point up, left and back, as seen from behind the camera. Here they are turned
/// around, so that they point up, right and forward. GoPro writes orientation and gravity in the
/// order left, up, back. Turns that are made from these look mirrored, so the first two are
/// exchanged. This was found by comparing the sensors of real cameras with their pictures.
struct GoProSensor: GoProCollector {
  /// `Rule` tells how to get one measurement out of the columns.
  ///
  /// ## Purpose
  ///
  /// Describes a sensor without code of its own.
  private enum Rule {
    /// `number(column:factor:range:)` is a single number.
    ///
    /// - Parameters:
    ///   - column: `Int`. Where the number is.
    ///   - factor: `Double`. What one step is worth in standard units.
    ///   - range: `ClosedRange<Double>`. Which results are possible. All others are left out.
    case number(column: Int, factor: Double, range: ClosedRange<Double>)

    /// `level` is the first number, an average that must fit to the peak in the second one.
    ///
    /// It cannot be louder than the peak, or much quieter. A HERO8 writes such numbers.
    case level

    /// `vector` is made of the first three numbers.
    case vector

    /// `motion` is made of the first three numbers, which are up, left and back.
    case motion

    /// `direction` is made of the first three numbers. It has no strength.
    case direction

    /// `orientation` is a turn, made of four numbers.
    case orientation

    /// `state` tells by the first number if something is on.
    case state

    /// `width` is how many columns are needed.
    ///
    /// `Int`. Cameras may write more of them.
    var width: Int {
      switch self {
      case .number(let column, _, _): column + 1
      case .vector, .motion, .direction: 3
      case .orientation: 4
      case .level: 2
      case .state: 1
      }
    }
  }

  /// `positive` are the numbers that make sense for something that cannot be negative.
  ///
  /// `ClosedRange<Double>`. Without infinity.
  private static let positive = 0...Double.greatestFiniteMagnitude

  /// `rules` tells what the columns of each stream mean.
  ///
  /// `[FourCharacterCode: [(kind: MeasurementKind, rule: Rule)]]`. Compasses are missing, because
  /// nobody describes the directions of their axes.
  private static let rules: [FourCharacterCode: [(kind: MeasurementKind, rule: Rule)]] = [
    "ACCL": [(.acceleration, .motion)],
    "GYRO": [(.rotation, .motion)],
    "GRAV": [(.gravity, .direction)],
    "CORI": [(.cameraOrientation, .orientation)],
    "IORI": [(.pictureOrientation, .orientation)],
    "SHUT": [(.exposureTime, .number(column: 0, factor: 1, range: positive))],
    "ISOE": [(.sensitivity, .number(column: 0, factor: 1, range: positive))],
    "ISOG": [(.sensitivity, .number(column: 0, factor: 100, range: positive))],
    "WBAL": [(.colorTemperature, .number(column: 0, factor: 1, range: positive))],
    "WRGB": [(.colorGains, .vector)],
    "YAVG": [(.brightness, .number(column: 0, factor: 1 / 255, range: 0...1))],
    "UNIF": [(.evenness, .number(column: 0, factor: 1, range: 0...1))],
    "AALP": [
      (.soundLevel, .level),
      (.soundPeak, .number(column: 1, factor: 1, range: -200...0)),
    ],
    "WNDM": [(.windFilter, .state), (.windNoise, .number(column: 1, factor: 0.01, range: 0...1))],
    "MWET": [(.wetMicrophone, .state)],
  ]

  /// `rules` tells what the columns of this stream mean.
  ///
  /// `[(kind: MeasurementKind, rule: Rule)]`. Never empty.
  private let rules: [(kind: MeasurementKind, rule: Rule)]

  /// `readings` holds all pieces together.
  ///
  /// `GoProReadings`. In the order of the recording.
  private var readings = GoProReadings(times: [], columns: [])

  /// `temperatures` tells how warm the sensor was.
  ///
  /// `SeriesBuilder<Double>`. In kelvin, once for each piece. Only for the acceleration sensor.
  private var temperatures = SeriesBuilder<Double>()

  /// `init(_:)` starts with nothing.
  ///
  /// The result is `nil` if nobody knows what the stream means.
  ///
  /// - Parameter stream: `GPMFStream`. The first piece of the stream.
  init?(_ stream: GPMFStream) {
    guard let rules = Self.rules[stream.key] else { return nil }
    self.rules = rules
    hasTemperature = stream.key == "ACCL" && stream.number("TMPC") != nil
  }

  /// `hasTemperature` tells if the temperature of the sensor was recorded.
  ///
  /// `Bool`. Other sensors in the same part of the camera repeat it, so it is taken only once.
  private let hasTemperature: Bool

  /// `kinds` tells what the sensor measures.
  ///
  /// `[MeasurementKind]`. In the order of the columns.
  var kinds: [MeasurementKind] {
    rules.map(\.kind) + (hasTemperature ? [.sensorTemperature] : [])
  }

  /// `add(_:from:at:)` adds the readings of one piece of telemetry.
  ///
  /// - Parameters:
  ///   - readings: `GoProReadings`. The values with their times.
  ///   - stream: `GPMFStream`. Holds the temperature.
  ///   - beat: `GoProRhythm.Beat`. Not needed, because the readings have their times.
  /// - Throws: `FileError`. `damaged` if there are not enough values in a reading.
  mutating func add(
    _ readings: GoProReadings, from stream: GPMFStream, at beat: GoProRhythm.Beat
  ) throws(FileError) {
    guard rules.allSatisfy({ $0.rule.width <= readings.columns.count }) else {
      throw stream.damage()
    }
    self.readings.append(readings)
    if hasTemperature, let time = readings.times.first, let celsius = stream.number("TMPC") {
      temperatures.add(MeasurementUnit.celsius.standardValue(from: celsius), at: time)
    }
  }

  /// `measurements` holds what was collected.
  ///
  /// `[MeasurementKind: MeasurementValues]`. Only those that have readings. Those without missing
  /// readings share their times.
  var measurements: [MeasurementKind: MeasurementValues] {
    var measurements: [MeasurementKind: MeasurementValues] = [:]
    guard let times = SampleTimes(readings.times), !times.moments.isEmpty else { return [:] }
    let columns = readings.columns.map(\.values)
    let rows = times.moments.indices
    for (kind, rule) in rules {
      switch rule {
      case .number(let column, let factor, let range):
        let values = columns[column].map { $0 * factor }
        measurements[kind] = Self.series(
          values.map { range.contains($0) ? $0 : nil }, at: times
        ).map(MeasurementValues.numbers)
      case .level:
        let levels = rows.map { row in
          (0...50).contains(columns[1][row] - columns[0][row]) ? columns[0][row] : nil
        }
        measurements[kind] = Self.series(levels, at: times).map(MeasurementValues.numbers)
      case .vector:
        measurements[kind] = SampleSeries(
          times: times, values: rows.map { SIMD3(columns[0][$0], columns[1][$0], columns[2][$0]) }
        ).map(MeasurementValues.vectors)
      case .motion:
        measurements[kind] = SampleSeries(
          times: times, values: rows.map { SIMD3(columns[0][$0], -columns[1][$0], -columns[2][$0]) }
        ).map(MeasurementValues.vectors)
      case .direction:
        let directions = rows.map { row -> SIMD3<Double>? in
          let direction = SIMD3(columns[1][row], -columns[0][row], -columns[2][row])
          let length = simd_length(direction)
          return length > 0 && length.isFinite ? direction / length : nil
        }
        measurements[kind] = Self.series(directions, at: times).map(MeasurementValues.vectors)
      case .orientation:
        let turns = rows.map { row in
          Orientation(
            simd_quatd(
              ix: columns[2][row], iy: -columns[1][row], iz: -columns[3][row],
              r: columns[0][row]))
        }
        measurements[kind] = Self.series(turns, at: times).map(MeasurementValues.orientations)
      case .state:
        measurements[kind] = SampleSeries(times: times, values: columns[0].map { $0 != 0 })
          .map(MeasurementValues.states)
      }
    }
    measurements[.sensorTemperature] = temperatures.series.map(MeasurementValues.numbers)
    return measurements
  }

  /// `series(_:at:)` leaves out what was not measured.
  ///
  /// - Parameters:
  ///   - values: `[Value?]`. One for each time.
  ///   - times: `SampleTimes`. The time of each reading.
  /// - Returns: `SampleSeries<Value>?`. `nil` if nothing was measured.
  private static func series<Value: Sendable>(
    _ values: [Value?], at times: SampleTimes
  ) -> SampleSeries<Value>? {
    let measured = values.compactMap(\.self)
    guard measured.count < values.count else { return SampleSeries(times: times, values: measured) }
    var moments = SeriesBuilder<Value>()
    for (value, time) in zip(values, times.moments) { moments.add(value, at: time) }
    return moments.series
  }
}
