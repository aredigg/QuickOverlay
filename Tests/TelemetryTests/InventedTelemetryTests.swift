// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import MovieContainer
import OverlayFoundation
import TestSupport
import Testing

/// `InventedTelemetryTests` guards that the telemetry in our tests is written as by a GoPro,
/// because a test with a wrong file proves nothing.
@Suite struct InventedTelemetryTests {
  /// `entriesHaveThePublishedForm()` fails if our entries differ from the example in GoPro's
  /// description of the format.
  @Test func entriesHaveThePublishedForm() {
    let device: [UInt8] = .gpmf(
      "DEVC", holding: .gpmf("DVID", "L", [UInt32(0x1001)]), .gpmf("DVNM", "Camera"))
    let words: [UInt32] = [
      0x4445_5643, 0x0001_001C, 0x4456_4944, 0x4C04_0001, 0x0000_1001, 0x4456_4E4D, 0x6301_0006,
      0x4361_6D65, 0x7261_0000,
    ]
    #expect(device == words.flatMap { [UInt8].number($0) })
    #expect(
      .gpmf("SIUN", "m/s²") == [0x53, 0x49, 0x55, 0x4E, 0x63, 1, 0, 4, 0x6D, 0x2F, 0x73, 0xB2])
    #expect(
      [UInt8].gpmf("ACCL", "s", axes: 3, [Int16](repeating: -2, count: 6)).prefix(10) == [
        0x41, 0x43, 0x43, 0x4C, 0x73, 6, 0, 2, 0xFF, 0xFE,
      ])
    let long: [UInt8] = .gpmf("STRM", holding: [UInt8](repeating: 0, count: 70_000))
    #expect(long.count == 70_008 && long.prefix(8) == [0x53, 0x54, 0x52, 0x4D, 0, 4, 0x44, 0x5C])
  }

  /// `everyReadingIsStoredOnce()` fails if an invented recording has other readings than the test
  /// thinks, or if they are not where a camera would store them.
  @Test func everyReadingIsStoredOnce() async throws {
    var sensor = TestStream(rate: 18.169) { times in
      .gpmf("TIME", "L", times.map { UInt32(($0 * 1000).rounded()) })
    }
    sensor.start = 0.25
    sensor.delays = [0, 0.09, -0.12]
    var video = TestVideo()
    video.add(
      (0..<60).map { .gpmf("DEVC", holding: sensor.entry(second: $0)) }, lasting: 1000,
      as: TestTrack())

    let movie = try await MovieFile(MemoryFile(video.bytes))
    var problems = movie.problems
    let track = try #require(movie.tracks.first)
    var readings: [UInt32] = []
    var counts: Set<Int> = []
    for sample in track.samples(noting: &problems) {
      let content = ByteView(try await movie.file.bytes(in: sample.range))
      let count = Int(try content.number(at: 34, as: UInt16.self))
      readings += try content.numbers(at: 36, count: count, as: UInt32.self)
      counts.insert(count)
      #expect(try content.number(at: 24, as: UInt32.self) == UInt32(readings.count))
    }
    #expect(problems == [] && counts.count > 3)
    #expect(readings == readings.indices.map { UInt32((sensor.time(of: $0) * 1000).rounded()) })
    #expect(readings.count == 1086)
  }
}
