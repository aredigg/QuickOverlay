// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import OverlayFoundation
import Telemetry
import TestSupport
import Testing

/// `GoProSampleTests` guards that recordings from real cameras are read correctly.
///
/// GoPro published them. Our own invented recordings can only have the surprises that we know.
@Suite struct GoProSampleTests {
  /// `Sample` is one of the published recordings.
  ///
  /// ## Purpose
  ///
  /// Each has something that the others do not have, such as faces, a drone or two lenses.
  enum Sample: String, CaseIterable {
    /// `hero5` is from a HERO5 Black.
    case hero5

    /// `hero6` is from a HERO6 Black, with faces.
    case hero6

    /// `hero6Sensor` is from a HERO6 Black with another sensor connected to it.
    case hero6Sensor = "hero6+ble"

    /// `hero7` is from a HERO7 Black.
    case hero7

    /// `hero8` is from a HERO8 Black.
    case hero8

    /// `fusion` is from a Fusion, which has two lenses.
    case fusion = "Fusion"

    /// `karma` is from a HERO5 Black on a Karma drone.
    case karma

    /// `maxAllAround` is from a MAX that recorded in all directions.
    case maxAllAround = "max-360mode"

    /// `maxOneSide` is from a MAX that recorded with one lens.
    case maxOneSide = "max-heromode"

    /// `bytes()` reads the file.
    ///
    /// - Returns: `[UInt8]`. Its content.
    /// - Throws: `any Error`. If the file is missing.
    func bytes() throws -> [UInt8] {
      [UInt8](try Self.data(rawValue, "raw"))
    }

    /// `recording()` opens the sample.
    ///
    /// - Returns: `GoProRecording`. The telemetry.
    /// - Throws: `any Error`. If the file is missing or cannot be read.
    func recording() async throws -> GoProRecording {
      try await GoProRecording(from: MemoryFile(bytes()))
    }

    /// `values()` reads the answer key.
    ///
    /// - Returns: `[Row]`. All rows of this sample.
    /// - Throws: `any Error`. If the file is missing.
    func values() throws -> [Row] {
      let text = String(decoding: try Self.data("GoProValues", "txt"), as: UTF8.self)
      var rows: [Row] = []
      for line in text.split(separator: "\n") {
        let words = line.split(separator: " ").map(String.init)
        guard words[0] == rawValue else { continue }
        let column = try #require(Int(words[2]))
        rows.append(
          Row(key: words[1], column: column, numbers: words[4...].compactMap(Double.init)))
      }
      return rows
    }

    /// `data(_:_:)` loads a file.
    ///
    /// - Parameters:
    ///   - name: `String`. Its name.
    ///   - kind: `String`. The end of its name.
    /// - Returns: `Data`. The content.
    /// - Throws: `any Error`. If the file is missing.
    private static func data(_ name: String, _ kind: String) throws -> Data {
      try Data(
        contentsOf: #require(
          Bundle.module.url(forResource: name, withExtension: kind, subdirectory: "Data")))
    }
  }

  /// `Row` is what another program found in one column of a stream.
  ///
  /// ## Purpose
  ///
  /// It is GoPro's own program. For the HERO6 and the Fusion, the axes were then sorted as GoPro
  /// describes them, because that program does not do it. It refuses the faces of the HERO6 and the
  /// sensors of the Karma, so an independent program was written for them. The depth pictures of
  /// the MAX are missing, because GoPro's program shows their changes too early. The fourth word in
  /// each line of the file tells which one it was.
  struct Row {
    /// `key` is the name of the stream.
    ///
    /// `String`. Such as "ACCL".
    let key: String

    /// `column` is the number of the axis.
    ///
    /// `Int`. The first one is zero.
    let column: Int

    /// `numbers` holds the results.
    ///
    /// `[Double]`. The number of values, the first one, the last one, and their sum.
    let numbers: [Double]
  }

  /// `valuesAreThoseOfGoPro(in:)` fails if a value of any stream differs from what GoPro's program
  /// reads, or if values are missing.
  ///
  /// - Parameter sample: `Sample`. The recording.
  /// - Throws: `any Error`. If a file is missing.
  @Test(arguments: Sample.allCases)
  func valuesAreThoseOfGoPro(in sample: Sample) async throws {
    let recording = try await sample.recording()
    var problems = recording.problems
    let columns = recording.streams.reduce(into: [:]) { columns, stream in
      columns["\(stream.key)"] = stream.readings(noting: &problems).columns.map(\.values)
    }
    #expect(problems == [])
    let rows = try sample.values()
    #expect(rows.count > 5)
    for row in rows {
      let values = try #require(columns[row.key]?[row.column], "\(row.key)")
      let found = [Double(values.count), values.first ?? 0, values.last ?? 0, values.reduce(0, +)]
      let limit = 1e-6 * (values.map(abs).max() ?? 0)
      let limits = [0, limit, limit, limit * Double(values.count)]
      #expect(
        zip(zip(found, row.numbers), limits).allSatisfy { abs($0.0 - $0.1) <= $1 },
        "\(row.key) \(row.column): \(found) instead of \(row.numbers)")
    }
  }

  /// `camerasAreUnderstood(_:up:right:forward:unknown:)` fails if units or axes are mixed up, or if
  /// a stream of a known camera is not used any more.
  ///
  /// The directions were compared with the pictures of the sample videos. The HERO6 looks down at
  /// a table, and the Fusion leans to its left. The other cameras were held nearly upright.
  ///
  /// - Parameters:
  ///   - sample: `Sample`. The recording.
  ///   - up: `ClosedRange<Double>`. The usual acceleration in this direction. In m/s².
  ///   - right: `ClosedRange<Double>`. The same to the right.
  ///   - forward: `ClosedRange<Double>`. The same to the front.
  ///   - unknown: `String`. The streams that the app does not understand.
  /// - Throws: `any Error`. If a file is missing.
  @Test(
    arguments: [
      (.hero5, 9...11, -1...1, -1.5...0, ""), (.hero6, 2...4, -1...1, -11 ... -9, "FCNM"),
      (.hero6Sensor, 9...11, -1...1, -1...1, "FCNM acc1"), (.hero7, 9...11, -2...0, -1...0, "SROT"),
      (.hero8, 9...11, -2...0, -1...0, ""), (.fusion, 8...10, 2...3, 0...1, "MAGN"),
      (
        .karma, 9...11, 0...1, 1...3,
        "FWVS KBAT GPRI ATTD GLPI VFRH SYST BPOS ATTR SIMU ESCS SCPR LNED CYTS CSEN"
      ),
      (.maxAllAround, 9...11, -1...0, 0...1, "MAGN DISP"),
      (.maxOneSide, 9...11, -1...1, -2...0, "MAGN"),
    ] as [(Sample, ClosedRange<Double>, ClosedRange<Double>, ClosedRange<Double>, String)])
  func camerasAreUnderstood(
    _ sample: Sample, up: ClosedRange<Double>, right: ClosedRange<Double>,
    forward: ClosedRange<Double>, unknown: String
  ) async throws {
    let recording = try await sample.recording()
    let names = recording.streams.filter(\.kinds.isEmpty).map { "\($0.key)" }
    #expect(names.joined(separator: " ") == unknown)
    var problems = recording.problems
    let motion = recording.streams.first { $0.kinds.contains(.acceleration) }
    guard case .vectors(let series)? = motion?.measurements(noting: &problems)[.acceleration]
    else {
      Issue.record("The acceleration was not found.")
      return
    }
    let mean = series.values.reduce(.zero, +) / Double(series.values.count)
    #expect(up.contains(mean.x) && right.contains(mean.y) && forward.contains(mean.z), "\(mean)")
    #expect(problems == [])
  }

  /// `placesAreRight(in:)` fails if latitude and longitude are exchanged, or are wrong in size.
  ///
  /// All samples with places were recorded beside the same building in California.
  ///
  /// - Parameter sample: `Sample`. The recording.
  /// - Throws: `any Error`. If a file is missing.
  @Test(arguments: [.hero5, .fusion, .maxAllAround, .maxOneSide] as [Sample])
  func placesAreRight(in sample: Sample) async throws {
    let recording = try await sample.recording()
    var problems = recording.problems
    let satellites = recording.streams.first { $0.kinds.contains(.place) }
    let building = try #require(Coordinate(latitude: 33.1266, longitude: -117.3273))
    guard case .places(let places)? = satellites?.measurements(noting: &problems)[.place] else {
      Issue.record("The places were not found.")
      return
    }
    #expect(places.values.count > 15)
    #expect(places.values.allSatisfy { Geodesic(from: building, to: $0).distance < 100 })
  }
}
