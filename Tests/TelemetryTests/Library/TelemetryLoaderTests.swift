// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import MovieContainer
import OverlayFoundation
import Synchronization
import Telemetry
import TestSupport
import Testing

/// `TelemetryLoaderTests` guards that many files can be opened together, without waiting for the
/// slowest one or stopping at the first damaged one.
@Suite(.timeLimit(.minutes(1))) struct TelemetryLoaderTests {
  /// `piece` is one second of telemetry.
  ///
  /// `[UInt8]`. From one sensor.
  private static let piece: [UInt8] = .gpmf(
    "DEVC", holding: .gpmf("DVID", "L", [UInt32(1)]),
    .gpmf("STRM", holding: .gpmf("HEAT", "B", [UInt8(1), 2, 3])))

  /// `places(_:)` invents addresses of files.
  ///
  /// - Parameter count: `Int`. How many are needed.
  /// - Returns: `[URL]`. Each ends with its number, counted from zero.
  private func places(_ count: Int) -> [URL] {
    (0..<count).map { URL(filePath: "/videos/\($0)") }
  }

  /// `everyFileIsHandedOver()` fails if a damaged or missing file hides the others, or if the app
  /// seems to work forever because of it.
  @Test func everyFileIsHandedOver() async {
    let loader = TelemetryLoader { (place) async throws(FileError) in
      switch place.lastPathComponent {
      case "1": throw .missing
      case "2": MemoryFile(Array("This is no video.".utf8))
      default: MemoryFile(Self.piece)
      }
    }
    let progress = ProgressManager(totalCount: 1)
    var streams: [URL: Int] = [:]
    var errors: [URL: MovieError] = [:]
    let places = places(9)
    await loader.load(places, progress: progress.subprogress(assigningCount: 1)) { file in
      switch file.result {
      case .success(let recording): streams[file.place] = recording.streams.count
      case .failure(let error): errors[file.place] = error
      }
    }
    #expect(errors == [places[1]: .unreadable(.missing), places[2]: .notAMovie])
    #expect(streams.count == 7 && streams.values.allSatisfy { $0 == 1 })
    #expect(progress.isFinished && progress.fractionCompleted == 1)
  }

  /// `fourFilesAreReadTogether()` fails if files are read one after the other, or if a folder with
  /// a thousand videos opens all of them at once.
  @Test func fourFilesAreReadTogether() async {
    let state = Mutex((started: 0, open: 0, most: 0))
    let loader = TelemetryLoader { (_) async throws(FileError) in
      state.withLock {
        $0.started += 1
        $0.open += 1
        $0.most = max($0.most, $0.open)
      }
      while state.withLock({ $0.started < 4 }) { await Task.yield() }
      for _ in 0..<100 { await Task.yield() }
      state.withLock { $0.open -= 1 }
      return MemoryFile(Self.piece)
    }
    let progress = ProgressManager(totalCount: 1)
    var count = 0
    await loader.load(places(20), progress: progress.subprogress(assigningCount: 1)) { _ in
      count += 1
    }
    #expect(count == 20 && state.withLock { $0.most } == 4)
  }

  /// `readyFilesDoNotWait()` fails if a file on a slow disk holds up all others.
  @Test func readyFilesDoNotWait() async {
    let count = Mutex(0)
    let loader = TelemetryLoader { (place) async throws(FileError) in
      while place.lastPathComponent == "0", count.withLock({ $0 < 9 }) { await Task.yield() }
      return MemoryFile(Self.piece)
    }
    let progress = ProgressManager(totalCount: 1)
    var names: [String] = []
    await loader.load(places(10), progress: progress.subprogress(assigningCount: 1)) { file in
      names.append(file.place.lastPathComponent)
      count.withLock { $0 += 1 }
    }
    #expect(names.count == 10 && names.last == "0")
  }

  /// `cancellingStopsEverything()` fails if closing a window lets the app go on reading, or shows
  /// a message about files that nobody wants any more.
  @Test func cancellingStopsEverything() async {
    let started = Mutex(0)
    let loader = TelemetryLoader { (_) async throws(FileError) in
      started.withLock { $0 += 1 }
      do {
        try await Task.sleep(for: .seconds(3600))
      } catch {
        throw .cancelled
      }
      return MemoryFile(Self.piece)
    }
    let places = places(10)
    let handedOver = Mutex(0)
    let task = Task {
      let progress = ProgressManager(totalCount: 1)
      await loader.load(places, progress: progress.subprogress(assigningCount: 1)) { _ in
        handedOver.withLock { $0 += 1 }
      }
    }
    while started.withLock({ $0 < 4 }) { await Task.yield() }
    task.cancel()
    await task.value
    #expect(handedOver.withLock { $0 } == 0 && started.withLock { $0 } == 4)
  }

  /// `progressIsShownWhileReading(isVideo:)` fails if the bar jumps from empty to full, although a
  /// long recording takes a while.
  ///
  /// - Parameter isVideo: `Bool`. `false` for telemetry that was copied out of a video.
  @Test(arguments: [true, false]) func progressIsShownWhileReading(isVideo: Bool) async {
    var video = TestVideo()
    let piece: [UInt8] = .gpmf(
      "DEVC", holding: .gpmf("DVID", "L", [UInt32(1)]),
      .gpmf("STRM", holding: .gpmf("HEAT", "B", [UInt8](repeating: 1, count: 3000))))
    let pieces = [[UInt8]](repeating: piece, count: 1200)
    video.add(pieces, lasting: 1000, as: TestTrack())
    let bytes = isVideo ? video.bytes : Array(pieces.joined())
    let progress = ProgressManager(totalCount: 1)
    let seen = Mutex<[Double]>([])
    let loader = TelemetryLoader { (_) async throws(FileError) in
      MemoryFile(size: bytes.count) { range in
        seen.withLock { $0.append(progress.fractionCompleted) }
        return Array(bytes[range])
      }
    }
    await loader.load(places(1), progress: progress.subprogress(assigningCount: 1)) { _ in }
    let steps = seen.withLock { $0 }
    #expect(steps.first == 0 && steps.contains { (0.2...0.8).contains($0) })
    #expect(progress.isFinished)
  }
}
