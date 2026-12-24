// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import MovieContainer
import OverlayFoundation
import TestSupport
import Testing
import simd

@testable import Telemetry

/// `GoProSensorTests` guards that the numbers of motion, camera, picture and sound sensors get
/// their right meaning, direction and unit.
@Suite struct GoProSensorTests {
  /// `measurements(_:)` reads a stream that lasts one second.
  ///
  /// - Parameter entries: `[UInt8]...`. The content of the entry `STRM`.
  /// - Returns: `[MeasurementKind: MeasurementValues]`. What the app finds.
  /// - Throws: `any Error`. If the video cannot be opened, or if the stream is damaged.
  private func measurements(
    _ entries: [UInt8]...
  ) async throws -> [MeasurementKind: MeasurementValues] {
    let stream = try await stream(Array(entries.joined()))
    var problems: [FileError] = []
    let measurements = stream.measurements(noting: &problems)
    #expect(problems == [] && Set(measurements.keys).isSubset(of: stream.kinds))
    return measurements
  }

  /// `stream(_:)` opens a video with one stream.
  ///
  /// - Parameter entries: `[UInt8]`. The content of the entry `STRM`.
  /// - Returns: `GoProStream`. The stream.
  /// - Throws: `any Error`. If the video cannot be opened, or has no stream.
  private func stream(_ entries: [UInt8]) async throws -> GoProStream {
    var video = TestVideo()
    video.add(
      [.gpmf("DEVC", holding: .gpmf("STRM", holding: entries))], lasting: 1000, as: TestTrack())
    return try #require(
      try await GoProRecording(MovieFile(MemoryFile(video.bytes))).streams.first)
  }

  /// `floats(_:_:axes:)` writes decimal numbers.
  ///
  /// - Parameters:
  ///   - key: `FourCharacterCode`. The name of the entry.
  ///   - values: `[Float]`. The numbers.
  ///   - axes: `Int`. How many of them belong together.
  /// - Returns: `[UInt8]`. The entry.
  private func floats(_ key: FourCharacterCode, _ values: [Float], axes: Int = 1) -> [UInt8] {
    .gpmf(key, "f", axes: axes, values.map(\.bitPattern))
  }

  /// `numbers(_:)` takes the numbers out of a measurement.
  ///
  /// - Parameter values: `MeasurementValues?`. The measurement.
  /// - Returns: `[Double]?`. Rounded to a millionth. `nil` if it does not hold numbers.
  private func numbers(_ values: MeasurementValues?) -> [Double]? {
    guard case .numbers(let series)? = values else { return nil }
    return series.values.map { ($0 * 1e6).rounded() / 1e6 }
  }

  /// `directionsFitTogether()` fails if a turned camera is shown turned the wrong way, or around
  /// the wrong axis.
  ///
  /// The camera tilts down by 90 degrees, so its right side stays where it is. The sky is then
  /// behind it. After that, it lies on its left side, and the sky is to its right. In the order of
  /// GoPro, the axis to the left is the first one.
  @Test func directionsFitTogether() async throws {
    let half = Int16((0.5.squareRoot() * 32767).rounded())
    let scale: [UInt8] = .gpmf("SCAL", "s", [Int16(32767)])
    let turned = try await measurements(
      scale, .gpmf("CORI", "s", axes: 4, [32767, 0, 0, 0, half, half, 0, 0, half, 0, 0, half]))
    let gravity = try await measurements(
      scale, .gpmf("GRAV", "s", axes: 3, [Int16(0), 32767, 0, 0, 0, 30000, -32767, 0, 0]))
    guard case .orientations(let turns)? = turned[.cameraOrientation],
      case .vectors(let ups)? = gravity[.gravity]
    else {
      Issue.record("Orientation or gravity was not found.")
      return
    }
    #expect(ups.values == [SIMD3(1, 0, 0), SIMD3(0, 0, -1), SIMD3(0, 1, 0)])
    let sky = zip(turns.values, ups.values).map { $0.rotation.act($1) }
    #expect(sky.count == 3 && sky.allSatisfy { simd_distance($0, SIMD3(1, 0, 0)) < 0.001 })
    let right = turns.values[1].rotation.act(SIMD3(0, 1, 0))
    #expect(simd_distance(right, SIMD3(0, 1, 0)) < 0.001)
  }

  /// `turnsHaveTheRightSign()` fails if a camera that turns to the right is shown turning to the
  /// left.
  ///
  /// A positive turn around the axis that points up goes to the left. The rotation sensor and the
  /// orientation must agree.
  @Test func turnsHaveTheRightSign() async throws {
    let half = Int16((0.5.squareRoot() * 32767).rounded())
    let left = try await measurements(.gpmf("CORI", "s", axes: 4, [half, 0, half, 0]))
    guard case .orientations(let turns)? = left[.cameraOrientation] else {
      Issue.record("The orientation was not found.")
      return
    }
    #expect(simd_distance(turns.values[0].rotation.act(SIMD3(0, 0, 1)), SIMD3(0, -1, 0)) < 0.001)
    let rotation = try await measurements(floats("GYRO", [1, 0, 0], axes: 3))
    guard case .vectors(let speeds)? = rotation[.rotation] else {
      Issue.record("The rotation was not found.")
      return
    }
    #expect(simd_dot(speeds.values[0], turns.values[0].rotation.axis) > 0.99)
  }

  /// `everySensorHasStandardUnits(_:_:expected:)` fails if a sensor is taken for another one, or if
  /// its numbers are shown in the wrong unit.
  ///
  /// - Parameters:
  ///   - name: `FourCharacterCode`. The name of the stream.
  ///   - values: `[Float]`. Two readings.
  ///   - expected: `[MeasurementKind: [Double]]`. The numbers that belong to them.
  /// - Throws: `any Error`. If the video cannot be opened.
  @Test(
    arguments: [
      ("SHUT", [0.002, 0.004], [.exposureTime: [0.002, 0.004]]),
      ("ISOE", [100, 1600], [.sensitivity: [100, 1600]]),
      ("ISOG", [1.5, 16], [.sensitivity: [150, 1600]]),
      ("WBAL", [5500, 3200], [.colorTemperature: [5500, 3200]]),
      ("YAVG", [0, 51], [.brightness: [0, 0.2]]),
      ("UNIF", [0.25, 1], [.evenness: [0.25, 1]]),
      ("AALP", [-21, -14, -30, 0], [.soundLevel: [-21, -30], .soundPeak: [-14, 0]]),
      ("WNDM", [0, 8, 1, 99], [.windNoise: [0.08, 0.99]]),
    ] as [(FourCharacterCode, [Float], [MeasurementKind: [Double]])])
  func everySensorHasStandardUnits(
    _ name: FourCharacterCode, _ values: [Float], expected: [MeasurementKind: [Double]]
  ) async throws {
    let found = try await measurements(floats(name, values, axes: values.count / 2))
    #expect(found.compactMapValues(numbers) == expected)
  }

  /// `switchesAreStates()` fails if the app shows a number for something that is on or off.
  @Test func switchesAreStates() async throws {
    let wind = try await measurements(.gpmf("WNDM", "B", axes: 2, [UInt8(0), 8, 1, 9]))
    let wet = try await measurements(.gpmf("MWET", "B", axes: 3, [UInt8(1), 1, 100, 0, 1, 100]))
    guard case .states(let filter)? = wind[.windFilter],
      case .states(let microphone)? = wet[.wetMicrophone]
    else {
      Issue.record("A state was not found.")
      return
    }
    #expect(filter.values == [false, true] && microphone.values == [true, false])
  }

  /// `vectorsKeepTheirOrder(_:_:expected:)` fails if colors or directions are exchanged.
  ///
  /// GoPro counts movement to the left and to the back as positive.
  ///
  /// - Parameters:
  ///   - name: `FourCharacterCode`. The name of the stream.
  ///   - kind: `MeasurementKind`. What it measures.
  ///   - expected: `SIMD3<Double>`. The result.
  /// - Throws: `any Error`. If the video cannot be opened.
  @Test(
    arguments: [
      ("WRGB", .colorGains, SIMD3(2, 1, 1.5)), ("ACCL", .acceleration, SIMD3(2, -1, -1.5)),
      ("GYRO", .rotation, SIMD3(2, -1, -1.5)),
    ] as [(FourCharacterCode, MeasurementKind, SIMD3<Double>)])
  func vectorsKeepTheirOrder(
    _ name: FourCharacterCode, _ kind: MeasurementKind, expected: SIMD3<Double>
  ) async throws {
    let found = try await measurements(floats(name, [2, 1, 1.5], axes: 3))
    guard case .vectors(let series)? = found[kind] else {
      Issue.record("The vectors were not found.")
      return
    }
    #expect(series.values == [expected])
  }

  /// `nonsenseIsLeftOut()` fails if the app shows what real cameras write when they do not know a
  /// value.
  ///
  /// The MAX writes huge negative numbers for the evenness, and a HERO8 gravity without a
  /// direction.
  @Test func nonsenseIsLeftOut() async throws {
    let evenness = try await measurements(floats("UNIF", [0.5, -108_968.6, .nan, 0.25]))
    #expect(numbers(evenness[.evenness]) == [0.5, 0.25])
    guard case .numbers(let series)? = evenness[.evenness] else { return }
    #expect(series.times.moments.map(\.nanoseconds) == [0, 750_000_000])
    #expect(try await measurements(.gpmf("GRAV", "s", axes: 3, [Int16(0), 0, 0])).isEmpty)
  }

  /// `impossibleSoundLevelsAreLeftOut()` fails if a sound meter jumps between silence and the
  /// loudest level, as the numbers of a HERO8 do.
  ///
  /// The peaks of that camera are right.
  @Test func impossibleSoundLevelsAreLeftOut() async throws {
    let levels: [Int8] = [0, -40, -101, -30, -128, -128, -18, -11, -20, -20, -70, -20]
    let found = try await measurements(.gpmf("AALP", "b", axes: 2, levels))
    #expect(numbers(found[.soundLevel]) == [-128, -18, -20, -70])
    #expect(numbers(found[.soundPeak]) == [-40, -30, -128, -11, -20, -20])
  }

  /// `temperatureComesWithTheMotion()` fails if the temperature is lost, or shown twice.
  @Test func temperatureComesWithTheMotion() async throws {
    let warm = floats("TMPC", [31.5])
    let found = try await measurements(warm, floats("ACCL", [9.8, 0, 0], axes: 3))
    #expect(numbers(found[.sensorTemperature]) == [304.65])
    #expect(try await stream(warm + floats("GYRO", [0, 0, 0], axes: 3)).kinds == [.rotation])
    #expect(try await stream(floats("ACCL", [0, 0, 0], axes: 3)).kinds == [.acceleration])
  }

  /// `unknownSensorsHaveNoMeaning()` fails if the app guesses what a stream is about.
  @Test func unknownSensorsHaveNoMeaning() async throws {
    let stream = try await stream(floats("MAGN", [25.9, -11.1, 23], axes: 3))
    var problems: [FileError] = []
    #expect(stream.kinds.isEmpty && stream.measurements(noting: &problems).isEmpty)
    #expect(stream.readings(noting: &problems).columns.count == 3 && problems == [])
  }

  /// `missingColumnsAreRefused(_:)` fails if a stream with less numbers than its name promises
  /// crashes the app, or is accepted without a word.
  ///
  /// - Parameter name: `FourCharacterCode`. The name of the stream.
  /// - Throws: `any Error`. If the video cannot be opened.
  @Test(
    arguments: ["ACCL", "GRAV", "CORI", "AALP", "WNDM", "FACE", "HUES", "SCEN"]
      as [FourCharacterCode])
  func missingColumnsAreRefused(_ name: FourCharacterCode) async throws {
    let stream = try await stream(floats(name, [0.5]))
    var problems: [FileError] = []
    #expect(!stream.kinds.isEmpty && stream.measurements(noting: &problems).isEmpty)
    #expect(problems.count == 1)
  }

  /// `everyNumberHasAUnit()` fails if a number could not be written on an item, because nobody
  /// knows its units.
  @Test func everyNumberHasAUnit() async throws {
    let names: [FourCharacterCode] = [
      "ACCL", "GYRO", "GRAV", "CORI", "IORI", "SHUT", "ISOE", "ISOG", "WBAL", "WRGB", "YAVG",
      "UNIF", "AALP", "WNDM", "MWET",
    ]
    var kinds: Set<MeasurementKind> = []
    for name in names {
      for (kind, values) in try await measurements(floats(name, [0, 0, 1, 0], axes: 4)) {
        kinds.insert(kind)
        switch values {
        case .numbers, .vectors: #expect(kind.quantity != nil, "\(kind)")
        default: #expect(kind.quantity == nil, "\(kind)")
        }
      }
    }
    #expect(kinds.count == 16)
  }
}
