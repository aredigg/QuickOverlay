// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import OverlayFoundation
import TestSupport
import Testing

@testable import Telemetry

/// `GPMFStreamTests` guards that values get their right size, unit and direction, because a wrong
/// scale looks like a real measurement.
@Suite struct GPMFStreamTests {
  /// `columns(_:from:)` reads a stream.
  ///
  /// - Parameters:
  ///   - entries: `[UInt8]...`. All entries of the stream.
  ///   - device: `String?`. The name of the camera.
  /// - Returns: `[GoProColumn]`. Its values.
  /// - Throws: `FileError`. If a value cannot be explained, or if the stream has no readings.
  private func columns(_ entries: [UInt8]..., from device: String? = nil) throws -> [GoProColumn] {
    var problems: [FileError] = []
    let stream = GPMFStream(ByteView(Array(entries.joined())), from: device, noting: &problems)
    #expect(problems == [])
    return try #require(stream).columns()
  }

  /// `everyValueHasItsScaleAndUnit()` fails if a position, a height or a speed has the wrong size
  /// or unit.
  @Test func everyValueHasItsScaleAndUnit() throws {
    let columns = try columns(
      .gpmf("UNIT", "c", size: 3, Array("degdegm\0\0m/sm/s".utf8)),
      .gpmf("SCAL", "l", [Int32(10_000_000), 10_000_000, 1000, 1000, 100]),
      .gpmf("GPS5", "l", axes: 5, [Int32(331_264_969), -1_173_273_542, -20_184, 167, 19]))
    #expect(columns.map(\.unit) == ["deg", "deg", "m", "m/s", "m/s"])
    #expect(columns.map(\.values) == [[33.1264969], [-117.3273542], [-20.184], [0.167], [0.19]])
  }

  /// `oneScaleCountsForAllAxes(_:expected:)` fails if the unit that belongs to all axes is lost.
  ///
  /// Every model writes it in another way.
  ///
  /// - Parameters:
  ///   - unit: `[UInt8]`. The entry with the unit.
  ///   - expected: `[String?]`. The units of two axes.
  /// - Throws: `FileError`. If a value cannot be explained.
  @Test(
    arguments: [
      (.gpmf("SIUN", "c", size: 5, Array("rad/s".utf8)), ["rad/s", "rad/s"]),
      (.gpmf("SIUN", "rad/s"), ["rad/s", "rad/s"]), (.gpmf("UNIT", "ss"), ["s", "s"]),
      (.gpmf("UNIT", "c", size: 2, Array("m\0\0\0".utf8)), ["m", nil]),
      (.gpmf("UNIT", "c", size: 2, Array("m\0s\0g\0".utf8)), [nil, nil]),
      (.gpmf("UNIT", "c", size: 1, []), [nil, nil]), ([], [nil, nil]),
      (.gpmf("UNIT", "c", size: 1, [0x67]) + .gpmf("SIUN", "c", size: 1, [0x4E]), ["N", "N"]),
      (.gpmf("SIUN", "c", size: 1, [0x4E]) + .gpmf("UNIT", "c", size: 1, [0x67]), ["N", "N"]),
    ] as [([UInt8], [String?])])
  func oneScaleCountsForAllAxes(_ unit: [UInt8], expected: [String?]) throws {
    let columns = try columns(
      unit, .gpmf("SCAL", "s", [Int16(4)]), .gpmf("DATA", "s", axes: 2, [Int16(1), 2, -3, 4]))
    #expect(columns.map(\.values) == [[0.25, -0.75], [0.5, 1]])
    #expect(columns.map(\.unit) == expected)
  }

  /// `namesAreNotScaled()` fails if the kind of a scene is changed by a scale, or if the scale of
  /// one value is used for another one.
  @Test func namesAreNotScaled() throws {
    let snow: [UInt8] = Array("SNOW".utf8) + .number(UInt16(500)) + [7, 0x41]
    let columns = try columns(
      .gpmf("TYPE", "FSBc"), .gpmf("SCAL", "S", [UInt16(9), 1000, 1, 5]),
      .gpmf("SCEN", "?", size: 8, snow))
    #expect(columns.map(\.values) == [[1_397_641_047], [0.5], [7], [65]])
  }

  /// `structuresHaveNoAxes()` fails if values that are no directions change their places.
  @Test func structuresHaveNoAxes() throws {
    let columns = try columns(
      .gpmf("TYPE", "BBB"), .gpmf("ORIN", "YxZ"), .gpmf("DATA", "?", size: 3, [1, 2, 3]))
    #expect(columns.map(\.values) == [[1], [2], [3]])
  }

  /// `explanationsCountFromTheirPlace()` fails if a new scale changes readings before it, or if the
  /// old one is still used after it.
  @Test func explanationsCountFromTheirPlace() throws {
    let columns = try columns(
      .gpmf("DATA", "B", size: 1, [60]), .gpmf("SCAL", "B", size: 1, [2]),
      .gpmf("DATA", "B", size: 1, [60]), .gpmf("SCAL", "B", size: 1, [3]),
      .gpmf("DATA", "B", size: 1, [60, 30]))
    #expect(columns.map(\.values) == [[60, 30, 20, 10]])
  }

  /// `motionHasTheAxesOfTheCamera(_:_:expected:)` fails if a camera that lies flat seems to stand
  /// on its side.
  ///
  /// The letters are those of real models. All of them give up, left and back.
  ///
  /// - Parameters:
  ///   - sensor: `String?`. The axes of the sensor.
  ///   - camera: `String?`. The axes that the camera wants.
  ///   - expected: `[[Double]]`. The three axes afterwards.
  /// - Throws: `FileError`. If a value cannot be explained.
  @Test(
    arguments: [
      ("YxZ", "ZXY", [[3], [-2], [1]]), ("ZXY", "XYZ", [[2], [3], [1]]),
      ("zxY", "ZXY", [[-1], [-2], [3]]),
      ("XzY", "ZXY", [[-2], [1], [3]]), ("ZXY", nil, [[1], [2], [3]]),
      ("YxZ", nil, [[3], [-2], [1]]), (nil, nil, [[1], [2], [3]]), (nil, "ZXY", [[1], [2], [3]]),
      ("ZX", "ZX", [[1], [2], [3]]), ("ZXYW", nil, [[1], [2], [3]]),
    ] as [(String?, String?, [[Double]])])
  func motionHasTheAxesOfTheCamera(
    _ sensor: String?, _ camera: String?, expected: [[Double]]
  ) throws {
    let columns = try columns(
      sensor.map { .gpmf("ORIN", $0) } ?? [], camera.map { .gpmf("ORIO", $0) } ?? [],
      .gpmf("ACCL", "s", axes: 3, [Int16(1), 2, 3]))
    #expect(columns.map(\.values) == expected)
  }

  /// `silentCamerasAreKnown(_:_:expected:)` fails if up is taken for forward in cameras that do not
  /// write how their sensors are built in, or if they are not believed when they do.
  ///
  /// - Parameters:
  ///   - device: `String`. The name of the camera.
  ///   - key: `FourCharacterCode`. The name of the stream.
  ///   - expected: `[[Double]]`. The three axes afterwards.
  /// - Throws: `any Error`. If a value cannot be explained.
  @Test(
    arguments: [
      ("Hero6 Black", "ACCL", [[3], [-2], [1]]), ("Hero6 Black", "GYRO", [[3], [-2], [1]]),
      ("Fusion", "ACCL", [[3], [2], [-1]]), ("Fusion", "MAGN", [[1], [2], [3]]),
      ("Camera", "ACCL", [[1], [2], [3]]),
    ] as [(String, FourCharacterCode, [[Double]])])
  func silentCamerasAreKnown(
    _ device: String, _ key: FourCharacterCode, expected: [[Double]]
  ) throws {
    let data: [UInt8] = .gpmf(key, "s", axes: 3, [Int16(1), 2, 3])
    #expect(try columns(data, from: device).map(\.values) == expected)
    let stated = try columns(.gpmf("ORIN", "ZXY"), data, from: device)
    #expect(stated.map(\.values) == [[1], [2], [3]])
  }

  /// `exactMatrixReplacesTheLetters()` fails if the correction of a tilted sensor is ignored, or if
  /// rows and columns are exchanged.
  @Test func exactMatrixReplacesTheLetters() throws {
    func matrix(_ factors: [Float]) -> [UInt8] {
      .gpmf("MTRX", "f", size: 36, factors.flatMap { [UInt8].number($0.bitPattern) })
    }
    let letters: [UInt8] = .gpmf("ORIN", "YxZ") + .gpmf("ORIO", "ZXY")
    let data: [UInt8] = .gpmf("ACCL", "s", axes: 3, [Int16(1), 2, 3, 10, 20, 30])
    let exact = try columns(matrix([0, 0.5, 2, 1, 0, 0, 0, 0, -1]), letters, data)
    #expect(exact.map(\.values) == [[7, 70], [1, 10], [-3, -30]])
    let simple = try columns(matrix([0, 1, 0, 1, 0, 0, 0, 0, 1]), letters, data)
    #expect(simple.map(\.values) == [[3, 30], [-2, -20], [1, 10]])
  }

  /// `wrongExplanationsAreRefused(_:_:)` fails if values that cannot be right are shown.
  ///
  /// - Parameters:
  ///   - what: `String`. What is wrong. Shown if the test fails.
  ///   - explanation: `[UInt8]`. An entry that does not fit to three axes.
  @Test(
    arguments: [
      ("two scales", .gpmf("SCAL", "s", [Int16(1), 2])),
      ("no scale", .gpmf("SCAL", "s", size: 2, [])),
      ("scale zero", .gpmf("SCAL", "s", [Int16(1), 0, 1])),
      ("scale as text", .gpmf("SCAL", "u", size: 1, [0x39])),
      ("small matrix", .gpmf("MTRX", "s", [Int16(1), 0, 0, 1])),
      ("axis twice", .gpmf("ORIN", "ZXx")), ("another axis", .gpmf("ORIN", "ZXW")),
    ] as [(String, [UInt8])])
  func wrongExplanationsAreRefused(_ what: String, _ explanation: [UInt8]) {
    #expect(throws: FileError.damaged(position: 8), "\(what)") {
      try columns(explanation, .gpmf("ACCL", "s", axes: 3, [Int16(1), 2, 3]))
    }
  }
}
