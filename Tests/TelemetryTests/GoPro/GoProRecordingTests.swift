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

  /// `aFileKnowsItsPartOfTheRecording(_:_:)` fails if the app cannot tell which pictures of a long
  /// recording are in a file, or if it believes numbers that make no sense.
  ///
  /// - Parameters:
  ///   - totals: `[UInt32?]`. How many pictures the camera has counted after each second. The last
  ///     two were taken in this second. `nil` if it does not count.
  ///   - expected: `Range<Int>?`. The numbers of the pictures. `nil` if nobody can know, for
  ///     example because the file holds several recordings.
  /// - Throws: `any Error`. If the video cannot be opened.
  @Test(
    arguments: [
      ([2, 4, 6], 0..<6), ([102, 104], 100..<104), ([2], 0..<2), ([2, nil, 6], 0..<6),
      ([2, 4, 8, 10, 12], 0..<12), ([2, 4, 2, 4], nil), ([2, 4, 2], nil), ([2, 90], nil),
      ([4, 4], nil), ([2, nil], nil), ([nil, 4], nil), ([nil, nil], nil), ([], nil),
    ] as [([UInt32?], Range<Int>?)])
  func aFileKnowsItsPartOfTheRecording(
    _ totals: [UInt32?], _ expected: Range<Int>?
  ) async throws {
    let seconds = totals.map { total -> [UInt8] in
      let counted: [UInt8] = total.map { .gpmf("TSMP", "L", [$0]) } ?? []
      return device(
        2, "Belt", stream("Heart", .gpmf("TSMP", "L", [UInt32(7)]), .gpmf("BEAT", "B", [UInt8(1)])))
        + device(1, "Camera", stream("Exposure", counted, .gpmf("SHUT", "f", [UInt32(0), 0])))
    }
    #expect(try await GoProRecording.exposures(in: movie(seconds)) == expected)
  }

  /// `aFileCanEndAtAnyMoment(_:)` fails if the app does not know which part of a recording a file
  /// is, only because its first or its last second is not complete.
  ///
  /// - Parameter counts: `[Int]`. How many pictures are in each piece.
  /// - Throws: `any Error`. If the video cannot be opened.
  @Test(arguments: [[25, 25, 25, 25, 1], [3, 25, 26, 24, 25], [25, 1], [7]])
  func aFileCanEndAtAnyMoment(_ counts: [Int]) async throws {
    var total = 1000
    let seconds = counts.map { count -> [UInt8] in
      total += count
      let times = [UInt32](repeating: 0, count: count)
      return device(
        1, "Camera",
        stream("Exposure", .gpmf("TSMP", "L", [UInt32(total)]), .gpmf("SHUT", "f", times)))
    }
    #expect(try await GoProRecording.exposures(in: movie(seconds)) == 1000..<total)
  }

  /// `unknownStreamsAreKept()` fails if the user cannot see what a new camera records, because this
  /// app is older than the camera.
  @Test func unknownStreamsAreKept() async throws {
    let mixed =
      Array("GOOD".utf8) + [UInt8].number(Int16(-5)) + Array("260101120000.250".utf8)
      + [0x01, 0x23, 0x45, 0x67, 0x89, 0xAB, 0xCD, 0xEF, 0, 1, 2, 3, 4, 5, 6, 7]
    let recording = try await GoProRecording(
      movie([
        device(
          1, "Camera",
          stream(
            "New sensor", .gpmf("UNIT", "bar"), .gpmf("SCAL", "s", [Int16(10)]),
            .gpmf("NEW1", "S", [UInt16(15), 25])),
          stream("Mixed", .gpmf("TYPE", "FsUG"), .gpmf("NEW2", "?", size: 38, mixed)),
          stream("Log", .gpmf("NEW3", "All is well")), stream("Quiet", .gpmf("NEW4", "")),
          stream("Lines", .gpmf("NEW5", "c", size: 4, Array("one\0two\0".utf8)))),
        device(1, "Camera", stream("Log", .gpmf("NEW3", "Too warm"))),
      ]))
    var problems = recording.problems
    let readings = recording.streams.map { $0.readings(noting: &problems) }
    #expect(problems == [] && recording.streams.allSatisfy(\.kinds.isEmpty))
    #expect(recording.streams.map(\.key) == ["NEW1", "NEW2", "NEW3", "NEW4", "NEW5"])
    #expect(recording.streams[0].rate == 2)
    #expect(readings[0].columns == [GoProColumn(unit: "bar", values: [1.5, 2.5], texts: nil)])
    #expect(
      readings[1].columns.map(\.texts) == [
        ["GOOD"], nil, ["260101120000.250"], ["01234567-89AB-CDEF-0001-020304050607"],
      ])
    #expect(readings[1].columns[1].values == [-5])
    #expect(readings[2].columns.map(\.texts) == [["All is well", "Too warm"]])
    #expect(readings[2].times.map(\.nanoseconds) == [0, 1_000_000_000])
    #expect(readings[3].times.isEmpty && readings[4].columns.map(\.texts) == [["one", "two"]])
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
