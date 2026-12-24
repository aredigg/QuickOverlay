// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import MovieContainer
import OverlayFoundation
import TestSupport
import Testing

@testable import Telemetry

/// `BrokenRecordingTests` guards that no damaged file can crash the app, stop it or fill the
/// memory.
///
/// Memory cards lose data, copies stop too early, and a file from the internet can be anything.
@Suite(.timeLimit(.minutes(1))) struct BrokenRecordingTests {
  /// `readEverything(in:)` opens a file, and reads all that can still be read.
  ///
  /// - Parameter bytes: `[UInt8]`. The content of the file.
  /// - Returns: `Int`. The number of readings. Zero if the file cannot be opened.
  @discardableResult private func readEverything(in bytes: [UInt8]) async -> Int {
    guard let recording = try? await GoProRecording(from: MemoryFile(bytes)) else { return 0 }
    var problems = recording.problems
    var count = 0
    for stream in recording.streams {
      let readings = stream.readings(noting: &problems)
      _ = stream.measurements(noting: &problems)
      #expect(readings.columns.allSatisfy { $0.values.count == readings.times.count })
      count += readings.times.count
    }
    return count
  }

  /// `brokenTelemetryIsHarmless(from:)` fails if damage in the telemetry stops the app.
  ///
  /// 150 different files are made from each sample. Many of them can still be read in part, which
  /// must be so: a test with files that are refused at once proves nothing.
  ///
  /// - Parameter sample: `GoProSampleTests.Sample`. The recording that is damaged.
  /// - Throws: `any Error`. If the file is missing.
  @Test(arguments: GoProSampleTests.Sample.allCases)
  func brokenTelemetryIsHarmless(from sample: GoProSampleTests.Sample) async throws {
    let bytes = try sample.bytes()
    var generator = SeededGenerator(seed: UInt64(bytes.count))
    var used = 0
    for _ in 0..<150 where await readEverything(in: bytes.broken(using: &generator)) > 0 {
      used += 1
    }
    #expect(used > 50)
  }

  /// `brokenIndexesAreHarmless()` fails if damage in the list of tracks, samples, settings or marks
  /// stops the app.
  ///
  /// Only the end of the file is damaged, where all of these are.
  @Test func brokenIndexesAreHarmless() async throws {
    let settings: [UInt8] = .gpmf(
      "DEVC", holding: .gpmf("DVID", "L", [UInt32(1)]), .gpmf("DVNM", "Global Settings"),
      .gpmf("PTCL", "FLAT"), .gpmf("ZFOV", "f", [Float(90).bitPattern]),
      .gpmf("OTHR", "L", [UInt32(1), 2]))
    let marks: [UInt8] = .gpmf(
      "DEVC", holding: .gpmf("DVID", "F", size: 4, Array("HLMT".utf8)),
      .gpmf("DVNM", "Highlights"),
      .gpmf(
        "STRM", holding: .gpmf("TYPE", "LLLllfFff"),
        .gpmf("HLMT", "?", size: 36, [UInt8](repeating: 5, count: 72))))
    var video = TestVideo()
    video.details = .box(
      "udta", .box("GPMF", settings + marks) + .box("HMMT", [0, 0, 0, 1, 0, 0, 1, 0]))
    video.add([[1, 2, 3]], lasting: 1000, as: .pictures(width: 16, height: 16))
    let samples = try [GoProSampleTests.Sample.hero5, .hero5].map { try $0.bytes() }
    video.add(samples, lasting: 1001, as: TestTrack())
    let bytes = video.bytes
    let index = 16 + 8 + 3 + samples.reduce(0) { $0 + $1.count }
    #expect(await readEverything(in: bytes) > 500)
    var generator = SeededGenerator(seed: 1)
    var used = 0
    for _ in 0..<1000 {
      let broken = bytes[..<index] + Array(bytes[index...]).broken(using: &generator)
      if await readEverything(in: Array(broken)) > 0 { used += 1 }
    }
    #expect(used > 200)
  }

  /// `overlappingPiecesAreReadOnce()` fails if a small file fills the memory, because its list
  /// names the same megabytes again and again.
  @Test func overlappingPiecesAreReadOnce() async throws {
    let piece: [UInt8] = .gpmf(
      "DEVC",
      holding: .gpmf("STRM", holding: .gpmf("DATA", "B", [UInt8](repeating: 1, count: 9000))))
    let count = UInt32(1000)
    var track = TestTrack()
    track.length = count * 1000
    track.tables =
      .table("stts", [1, count, 1000]) + .table("stsc", [1, 1, 1, 1])
      + .table("stsz", [UInt32(piece.count), count])
      + .table("stco", [count] + [UInt32](repeating: 8, count: Int(count)))
    let bytes: [UInt8] =
      .box("mdat", piece) + .box("moov", .table("mvhd", [0, 0, 1000, 0]), track.box)
    let file = MemoryFile(bytes)
    let recording = try await GoProRecording(from: file)
    #expect(recording.problems == [.damaged(position: 8)])
    #expect(recording.streams.count == 1)
    #expect(file.reads.reduce(0) { $0 + $1.count } < 3 * bytes.count)
  }

  /// `endlessStreamsAreCut()` fails if a small file can fill the memory with unpacked values, or if
  /// everything is lost when there are too many.
  @Test func endlessStreamsAreCut() async throws {
    let piece: [UInt8] = .gpmf(
      "DEVC", holding: .gpmf("STRM", holding: .gpmf("GYRO", "s", axes: 3, [Int16](1...12))))
    var video = TestVideo()
    video.add([piece, piece, piece, piece], lasting: 1000, as: TestTrack())
    let recording = try await GoProRecording(from: MemoryFile(video.bytes))
    var stream = try #require(recording.streams.first)
    stream.largestCount = 24
    var problems: [FileError] = []
    #expect(stream.readings(noting: &problems).times.count == 8 && problems.count == 1)
    guard case .vectors(let turns)? = stream.measurements(noting: &problems)[.rotation] else {
      Issue.record("The rotation was not found.")
      return
    }
    #expect(turns.values.count == 8 && problems.count == 2)
  }

  /// `nothingCannotBeCounted()` fails if an entry without content promises thousands of readings,
  /// which would need memory.
  @Test func nothingCannotBeCounted() throws {
    let empty: [UInt8] = .gpmfHeader("DATA", "c", size: 0, count: 65535)
    var problems: [FileError] = []
    let stream = try #require(GPMFStream(ByteView(empty), from: nil, noting: &problems))
    #expect(stream.count.readings == 0)
    #expect(try stream.columns().allSatisfy { $0.values.isEmpty })
  }
}
