// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import MovieContainer
import OverlayFoundation
import Synchronization
import TestSupport
import Testing

@testable import Telemetry

/// `GPMFFileTests` guards that telemetry without its video is as good as with it.
@Suite struct GPMFFileTests {
  /// `device(_:_:)` writes one device.
  ///
  /// - Parameters:
  ///   - number: `UInt32`. The number of the device.
  ///   - streams: `[UInt8]...`. The entries `STRM`.
  /// - Returns: `[UInt8]`. The entry `DEVC`.
  private func device(_ number: UInt32 = 1, _ streams: [UInt8]...) -> [UInt8] {
    .gpmf("DEVC", holding: .gpmf("DVID", "L", [number]), Array(streams.joined()))
  }

  /// `stream(_:_:count:stamp:)` writes one piece of a sensor.
  ///
  /// - Parameters:
  ///   - key: `FourCharacterCode`. The name of the readings.
  ///   - value: `UInt16`. The value of all readings.
  ///   - count: `Int`. How many there are.
  ///   - stamp: `Double?`. What the clock of the camera showed. In seconds. `nil` if it has none.
  /// - Returns: `[UInt8]`. The entry `STRM`.
  private func stream(
    _ key: FourCharacterCode, _ value: UInt16 = 0, count: Int, stamp: Double? = nil
  ) -> [UInt8] {
    let clock: [UInt8] = stamp.map { .gpmf("STMP", "J", [UInt64(($0 * 1e6).rounded())]) } ?? []
    return .gpmf(
      "STRM", holding: clock, .gpmf(key, "S", [UInt16](repeating: value, count: count)))
  }

  /// `readings(_:in:)` reads a sensor, and expects no damage.
  ///
  /// - Parameters:
  ///   - key: `FourCharacterCode`. The name of its entries.
  ///   - bytes: `[UInt8]`. The content of the file.
  /// - Returns: `GoProReadings`. All values with their times.
  /// - Throws: `any Error`. If the file cannot be opened, or if the sensor was not found.
  private func readings(
    _ key: FourCharacterCode, in bytes: [UInt8]
  ) async throws -> GoProReadings {
    let recording = try await GoProRecording(from: MemoryFile(bytes))
    var problems = recording.problems
    let readings = try #require(recording.streams.first { $0.key == key })
      .readings(noting: &problems)
    #expect(problems == [])
    return readings
  }

  /// `clockTellsWhenPiecesStart()` fails if each piece is believed to last equally long, or if a
  /// later recording in the same file is moved away because its clock shows something else.
  @Test func clockTellsWhenPiecesStart() async throws {
    let lengths = [1.07, 1.04, 1.04, 1.04, 1.04]
    let starts = [0] + lengths.indices.map { lengths[...$0].reduce(0, +) }
    let recordings = [998.0, 3, 5000].flatMap { clock in starts.dropLast().map { $0 + clock } }
    let bytes = recordings.flatMap { stamp in
      device(
        1, stream("SHUT", count: 26, stamp: stamp), stream("HEAT", count: 1, stamp: stamp + 0.25))
    }
    let times = try await readings("HEAT", in: bytes).times
    let expected = (0..<3).flatMap { recording in
      starts.dropLast().map { $0 + Double(recording) * 5.23 + 0.25 }
    }
    #expect(times.count == expected.count)
    for (time, expected) in zip(times, expected) {
      #expect(abs(Double(time.nanoseconds) / 1e9 - expected) < 1e-5)
    }
  }

  /// `picturesTellTheLength(_:_:expected:)` fails if the telemetry of an older camera runs too fast
  /// or too slow, because the pictures of another country are not recognized.
  ///
  /// - Parameters:
  ///   - pictures: `Int`. The number of exposure times in a piece. Zero to leave them out.
  ///   - motions: `Int`. The number of accelerations.
  ///   - expected: `Double`. The length of a piece. In seconds.
  /// - Throws: `any Error`. If the file cannot be opened.
  @Test(
    arguments: [
      (24, 203, 1.001), (24, 198, 1.001), (25, 204, 1), (25, 198, 1), (27, 216, 1.08),
      (30, 198, 1.001), (30, 204, 1.001), (60, 200, 1.001), (100, 200, 1), (240, 200, 1.001),
      (0, 200, 1.001), (30, 0, 1.001),
    ] as [(Int, Int, Double)])
  func picturesTellTheLength(_ pictures: Int, _ motions: Int, expected: Double) async throws {
    let bytes = (0..<9).flatMap { piece in
      let late = piece == 0 ? 1 : 0
      return device(
        1, stream("SHUT", count: max(0, pictures - late)),
        stream("ACCL", count: max(0, motions - 7 * late)), stream("HEAT", count: 1))
    }
    let last = try #require(await readings("HEAT", in: bytes).times.last)
    #expect(abs(Double(last.nanoseconds) / 1e9 - 8 * expected) < 1e-6)
  }

  /// `devicesOfOnePieceStayTogether()` fails if a sensor that was connected to the camera is
  /// shown at half of the speed, because its telemetry is taken for another second.
  @Test func devicesOfOnePieceStayTogether() async throws {
    let bytes = (0..<4).flatMap { piece in
      device(1, stream("ACCL", count: 200)) + device(9, stream("HEAT", UInt16(piece), count: 1))
        + device(7, [0, 0])
    }
    let heat = try await readings("HEAT", in: bytes)
    #expect(heat.times.map(\.nanoseconds) == [0, 1_001_000_000, 2_002_000_000, 3_003_000_000])
    #expect(heat.columns.map(\.values) == [[0, 1, 2, 3]])
  }

  /// `sensorsCanBeAlone()` fails if two seconds of a sensor are taken for one, because the camera
  /// wrote nothing in between, or if damage in a sensor is not reported.
  @Test func sensorsCanBeAlone() async throws {
    let heat = (0..<3).map { device(9, stream("HEAT", $0, count: 1)) }
    let camera = device(1, stream("ACCL", count: 200))
    let bytes = camera + heat[0] + heat[1] + heat[2] + camera
    let readings = try await readings("HEAT", in: bytes)
    #expect(readings.times.map(\.nanoseconds) == [0, 1_001_000_000, 2_002_000_000])
    #expect(readings.columns.map(\.values) == [[0, 1, 2]])
    let motion = try await self.readings("ACCL", in: bytes)
    #expect(motion.times.dropFirst(200).first?.nanoseconds == 2_002_000_000)
    let damaged = device(9, .gpmf("STRM", holding: .gpmfHeader("HEAT", "S", size: 2, count: 9)))
    let recording = try await GoProRecording(from: MemoryFile(camera + damaged))
    #expect(recording.problems.count == 1)
  }

  /// `longFilesAreReadInParts()` fails if a piece is lost where one part of the file ends, if a
  /// long recording is read at once, or if damage is reported at a wrong place.
  @Test func longFilesAreReadInParts() async throws {
    let counts = [30_000, 5, 1, 30_000, 600_000, 2, 30_000]
    let pieces = (0..<28).map { piece in
      let count = counts[piece % counts.count]
      let values = [UInt16](repeating: UInt16(piece), count: count)
      let axes = count >= 30_000 ? 20 : 1
      return device(1, .gpmf("STRM", holding: .gpmf("HEAT", "S", axes: axes, values)))
        + [UInt8](repeating: 0, count: piece % 3 * 4)
    }
    let file = MemoryFile(pieces.flatMap(\.self) + Array("DAMAGE!!".utf8))
    let content = try await GPMFFile(file)
    #expect(content.problem == .damaged(position: file.size - 8))
    var found: [Int] = []
    for piece in content.pieces {
      let part = try #require(piece.parts.first).content
      found.append(Int(try part.number(at: 8, as: UInt16.self)))
    }
    #expect(found == Array(0..<28))
    #expect(file.reads.allSatisfy { $0.count < 1_300_000 })
    #expect(file.reads.count < 2 * file.size / 1_048_576 + 5)
  }

  /// `damageKeepsTheRest(_:_:)` fails if a damaged end makes the whole file useless, if nobody is
  /// told about it, or if a wrong length fills the memory.
  ///
  /// - Parameters:
  ///   - end: `[UInt8]`. What follows after two good pieces.
  ///   - problem: `(Int) -> FileError?`. What is expected, from the place where the end starts.
  /// - Throws: `any Error`. If the file cannot be opened.
  @Test(
    arguments: [
      (.gpmfHeader("DEVC", "\0", size: 1, count: 900) + [1, 2, 3, 4], { _ in .incomplete }),
      (
        .gpmfHeader("DEVC", "\0", size: 255, count: 65535) + [UInt8](repeating: 1, count: 99),
        { .damaged(position: $0) }
      ),
      (Array("This is no telemetry.".utf8), { .damaged(position: $0) }),
      ([0, 0, 0, 0, 0, 0, 0, 0, 0, 0], { _ in nil }),
    ] as [([UInt8], @Sendable (Int) -> FileError?)])
  func damageKeepsTheRest(
    _ end: [UInt8], _ problem: @Sendable (Int) -> FileError?
  ) async throws {
    let good = device(1, stream("HEAT", 5, count: 2)) + device(1, stream("HEAT", 6, count: 2))
    let file = MemoryFile(good + end)
    let recording = try await GoProRecording(from: file)
    #expect(recording.problems == [problem(good.count)].compactMap(\.self))
    var problems: [FileError] = []
    let readings = recording.streams.first?.readings(noting: &problems)
    #expect(readings?.columns.map(\.values) == [[5, 5, 6, 6]])
  }

  /// `headersCanBeFilesToo()` fails if the settings that were copied out of a video are taken for a
  /// sensor.
  @Test func headersCanBeFilesToo() async throws {
    let header: [UInt8] = .gpmf(
      "DEVC", holding: .gpmf("DVID", "L", [UInt32(1)]), .gpmf("DVNM", "Video Global Settings"),
      .gpmf("STRM", holding: .gpmf("MINF", "HERO7 Black"), .gpmf("PTCL", "FLAT")))
    let recording = try await GoProRecording(
      from: MemoryFile(header + [UInt8](repeating: 0, count: 2000)))
    #expect(recording.streams.isEmpty)
    #expect(recording.camera == "HERO7 Black")
    #expect(recording.settings == [.colorProfile: .text("FLAT")])
    #expect(recording.problems == [])
  }

  /// `videosAreRecognized()` fails if a video must be opened in another way than a raw file.
  @Test func videosAreRecognized() async throws {
    var video = TestVideo()
    video.add([device(1, stream("HEAT", 5, count: 2))], lasting: 1000, as: TestTrack())
    let recording = try await GoProRecording(from: MemoryFile(video.bytes))
    #expect(recording.streams.map(\.key) == ["HEAT"])
  }

  /// `otherFilesAreRefused(_:)` fails if another file seems to be a recording without telemetry.
  ///
  /// - Parameter text: `String`. The content of the file.
  @Test(arguments: ["DEV", "<gpx></gpx> and more text"])
  func otherFilesAreRefused(_ text: String) async {
    await #expect(throws: MovieError.notAMovie) {
      try await GoProRecording(from: MemoryFile(Array(text.utf8)))
    }
  }

  /// `progressIsShownWhileReading()` fails if the bar jumps from empty to full, although a long
  /// file takes a while.
  @Test func progressIsShownWhileReading() async throws {
    let piece = device(1, stream("HEAT", 5, count: 30_000))
    let bytes = Array([[UInt8]](repeating: piece, count: 60).joined())
    let progress = ProgressManager(totalCount: 1)
    let seen = Mutex<[Double]>([])
    let file = MemoryFile(size: bytes.count) { range in
      seen.withLock { $0.append(progress.fractionCompleted) }
      return Array(bytes[range])
    }
    _ = try await GoProRecording(from: file, progress: progress.subprogress(assigningCount: 1))
    let steps = seen.withLock { $0 }
    #expect(steps.first == 0 && steps.contains { (0.2...0.8).contains($0) })
    #expect(progress.isFinished)
  }

  /// `brokenDisksAreReported()` fails if a file seems to be shorter because the disk failed.
  @Test func brokenDisksAreReported() async {
    let start = device(1, stream("HEAT", 5, count: 2))
    let file = MemoryFile(size: 3_000_000) { range throws(FileError) in
      guard range.lowerBound == 0 else { throw .forbidden }
      return start + [UInt8](repeating: 0, count: range.count).dropFirst(start.count)
    }
    await #expect(throws: MovieError.unreadable(.forbidden)) {
      try await GoProRecording(from: file)
    }
  }
}
