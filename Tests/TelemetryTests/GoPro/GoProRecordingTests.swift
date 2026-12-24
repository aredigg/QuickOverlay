// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import MovieContainer
import OverlayFoundation
import Synchronization
import TestSupport
import Testing

@testable import Telemetry

/// `GoProRecordingTests` guards that everything in the telemetry of a video is found, and that it
/// is kept apart correctly.
@Suite struct GoProRecordingTests {
  /// `movie(_:)` creates an open video.
  ///
  /// - Parameter payloads: `[[UInt8]]`. The telemetry of each second.
  /// - Returns: `MovieFile`. A video with nothing but telemetry.
  /// - Throws: `MovieError`. If the video cannot be opened.
  private func movie(_ payloads: [[UInt8]]) async throws(MovieError) -> MovieFile {
    var video = TestVideo()
    video.add(payloads, lasting: 1000, as: TestTrack())
    return try await MovieFile(MemoryFile(video.bytes))
  }

  /// `stream(_:_:)` writes one second of a sensor.
  ///
  /// - Parameters:
  ///   - name: `String`. The name of the stream.
  ///   - data: `[UInt8]...`. The entries that follow.
  /// - Returns: `[UInt8]`. The entry `STRM`.
  private func stream(_ name: String, _ data: [UInt8]...) -> [UInt8] {
    .gpmf("STRM", holding: .gpmf("STNM", name), Array(data.joined()))
  }

  /// `device(_:_:_:)` writes one second of a device.
  ///
  /// - Parameters:
  ///   - number: `UInt32`. The number of the device.
  ///   - name: `String`. Its name.
  ///   - streams: `[UInt8]...`. The entries of its sensors.
  /// - Returns: `[UInt8]`. The entry `DEVC`.
  private func device(_ number: UInt32, _ name: String, _ streams: [UInt8]...) -> [UInt8] {
    .gpmf(
      "DEVC", holding: .gpmf("DVID", "L", [number]), .gpmf("DVNM", name), Array(streams.joined()))
  }

  /// `readingsStayInOrder()` fails if readings are lost, doubled or mixed up, although the camera
  /// stores another number of them every second and the pieces are read at the same time.
  @Test func readingsStayInOrder() async throws {
    var sensor = TestStream(rate: 197.3) { times in
      .gpmf("TIME", "L", axes: 2, times.flatMap { [UInt32($0 * 10_000), UInt32($0)] })
    }
    sensor.delays = [0, 0.09, -0.12]
    let recording = try await GoProRecording(
      movie((0..<50).map { .gpmf("DEVC", holding: sensor.entry(second: $0)) }))
    let stream = try #require(recording.streams.first)
    var problems = recording.problems
    let columns = stream.readings(noting: &problems).columns.map(\.values)
    #expect(problems == [] && recording.streams.count == 1)
    #expect(stream.device == nil && stream.name == nil && stream.key == "TIME")
    #expect(columns.count == 2 && columns[0].count > 9800)
    #expect(columns[0] == columns[0].indices.map { (sensor.time(of: $0) * 10_000).rounded(.down) })
    #expect(columns[1] == columns[0].indices.map { sensor.time(of: $0).rounded(.down) })
  }

  /// `sensorsAreKeptApart()` fails if two devices, or two sensors of the same kind, are taken for
  /// one, or if a sensor is lost because it starts late or pauses.
  @Test func sensorsAreKeptApart() async throws {
    func heat(_ value: UInt8) -> [UInt8] { .gpmf("HEAT", "B", size: 1, [value]) }
    let recording = try await GoProRecording(
      movie([
        device(1, "Camera", stream("Left", heat(1)), stream("Right", heat(2)))
          + device(2, "Belt", stream("Skin", heat(3))),
        device(2, "Belt", stream("Skin", heat(4))),
        device(1, "Camera", stream("Left", heat(5)), stream("Right", heat(6)))
          + device(2, "Belt", stream("Pulse", .gpmf("BEAT", "B", size: 1, [7]))),
      ]))
    #expect(recording.streams.map(\.device) == ["Camera", "Camera", "Belt", "Belt"])
    #expect(recording.streams.map(\.name) == ["Left", "Right", "Skin", "Pulse"])
    #expect(recording.streams.map(\.key) == ["HEAT", "HEAT", "HEAT", "BEAT"])
    var problems = recording.problems
    let values = recording.streams.map { $0.readings(noting: &problems).columns.map(\.values) }
    #expect(values == [[[1, 5]], [[2, 6]], [[3, 4]], [[7]]])
    #expect(problems == [])
  }

  /// `readingsAreFoundAmongExplanations()` fails if the app takes an explanation for a reading, or
  /// loses readings that were written separately for each picture, in a structure or packed.
  @Test func readingsAreFoundAmongExplanations() async throws {
    let face: [UInt8] = [0, 9, 0x40, 0, 0, 0]
    let packed: [UInt8] = [0x42, 1, 0, 5, 200, 1, 0xE3, 0xC5]
    let recording = try await GoProRecording(
      movie([
        device(
          1, "Camera", stream("Nothing recorded"),
          stream("Nested", .gpmf("NEST", holding: .gpmf("HEAT", "B", size: 1, [1]))),
          stream("Nothing but a scale", .gpmf("SCAL", "s", [Int16(9)])),
          stream(
            "Faces", .gpmf("TYPE", "Sf"), .gpmf("FACE", "?", size: 6, face),
            .gpmf("FACE", "?", size: 6, []), .gpmf("FACE", "?", size: 6, face + face)),
          stream(
            "Depth", .gpmf("DISP", "#", size: 1, packed), .gpmf("FREE", "c", size: 1, [0, 0])),
          .gpmf("LATE", "B", size: 1, [1]))
      ]))
    #expect(recording.streams.map(\.key) == ["FACE", "DISP"])
    var problems = recording.problems
    #expect(
      recording.streams[0].readings(noting: &problems).columns.map(\.values) == [
        [9, 9, 9], [2, 2, 2],
      ])
    #expect(
      recording.streams[1].readings(noting: &problems).columns.map(\.values) == [
        [200, 200, 200, 200, 200]
      ])
    #expect(problems == [])
  }

  /// `damageStaysInItsPlace()` fails if one damaged second makes the others unusable, if nobody is
  /// told about it, or if the damage gives wrong values.
  @Test func damageStaysInItsPlace() async throws {
    let good = device(1, "Camera", stream("Heat", .gpmf("HEAT", "S", axes: 2, [UInt16(1), 2])))
    let cut: [UInt8] = .gpmf("GPSP", "S", [UInt16(5)]) + .gpmfHeader("HEAT", "S", size: 4, count: 9)
    let recording = try await GoProRecording(
      movie([
        good, device(1, "Camera", stream("Heat", cut)), [1, 2, 3, 4, 5, 6, 7, 8],
        device(1, "Camera", stream("Heat", .gpmf("HEAT", "S", axes: 3, [UInt16(1), 2, 3]))),
        device(1, "Camera", stream("Heat", .gpmf("HEAT", "x", size: 4, [1, 2, 3, 4]))), good,
      ]))
    #expect(recording.streams.map(\.key) == ["HEAT"] && recording.problems.count == 2)
    var problems: [FileError] = []
    #expect(
      recording.streams.first?.readings(noting: &problems).columns.map(\.values) == [
        [1, 1], [2, 2],
      ])
    #expect(problems.count == 2)
  }

  /// `otherVideosHaveNoTelemetry()` fails if the app takes something else for the telemetry of a
  /// GoPro.
  @Test func otherVideosHaveNoTelemetry() async throws {
    var video = TestVideo()
    video.add([[1, 2, 3, 4]], lasting: 1000, as: .pictures(width: 16, height: 16))
    let recording = try await GoProRecording(MovieFile(MemoryFile(video.bytes)))
    #expect(recording.streams.isEmpty && recording.problems == [])
  }

  /// `brokenDiskIsReported()` fails if telemetry seems to be complete although the disk was pulled
  /// out, or if the app goes on reading from it.
  @Test func brokenDiskIsReported() async throws {
    var video = TestVideo()
    video.add(
      [[UInt8]](repeating: device(1, "Camera"), count: 500), lasting: 1000, as: TestTrack())
    let bytes = video.bytes
    let isBroken = Mutex(false)
    let file = MemoryFile(size: bytes.count) { range throws(FileError) in
      guard !isBroken.withLock({ $0 }) else { throw .missing }
      return Array(bytes[range])
    }
    let movie = try await MovieFile(file)
    isBroken.withLock { $0 = true }
    let before = file.reads.count
    await #expect(throws: FileError.missing) { try await GoProRecording(movie) }
    #expect(file.reads.count - before <= 16)
  }

  /// `hugePiecesAreNotRead()` fails if a damaged table makes the app load a large part of a video
  /// into the memory.
  @Test func hugePiecesAreNotRead() async throws {
    var video = TestVideo()
    video.add([[UInt8](repeating: 0, count: 5_000_000)], lasting: 1000, as: TestTrack())
    let file = MemoryFile(video.bytes)
    let recording = try await GoProRecording(MovieFile(file))
    #expect(recording.streams.isEmpty && recording.problems.count == 1)
    #expect(file.reads.allSatisfy { $0.count < 5_000_000 })
  }
}
