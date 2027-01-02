// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import OverlayFoundation
import System
import Telemetry
import TestSupport
import Testing

@testable import MediaPipeline

/// `ReadAheadTests` guards that a slow disk delivers in time what a fast player needs.
@Suite(.timeLimit(.minutes(1))) @MainActor struct ReadAheadTests {
  /// `film()` invents a film with one picture for each second.
  ///
  /// - Returns: `(disk: MemoryFile, file: SleepyFile, storage: PictureStorage)`. What was read, the
  ///   file as the app sees it, and where the twelve pictures are. Each of them is a piece.
  /// - Throws: `any Error`. If the film cannot be opened.
  private func film() async throws -> (
    disk: MemoryFile, file: SleepyFile, storage: PictureStorage
  ) {
    var video = TestVideo()
    video.add(
      (0..<12).map { [UInt8](repeating: $0, count: 10) }, lasting: 30_000,
      as: .pictures(width: 1920, height: 1080))
    let disk = MemoryFile(video.bytes)
    let file = SleepyFile(disk)
    let recording = JoinedVideo([try await RecordedVideo(file)])
    return (disk, file, await PictureStorage(of: recording, largestPiece: 10))
  }

  /// `period(_:)` names a part of the film.
  ///
  /// - Parameter seconds: `ClosedRange<Double>`. From the first to the last moment.
  /// - Returns: `Range<VideoTime>`. The same.
  private func period(_ seconds: ClosedRange<Double>) -> Range<VideoTime> {
    let times = [seconds.lowerBound, seconds.upperBound].map {
      VideoTime(nanoseconds: Int64($0 * 1e9))
    }
    return times[0]..<times[1]
  }

  /// `everythingComesInTheRightOrder(isBackwards:)` fails if the player needs a picture that was
  /// not read, if one is read twice, or if more is read than it needs soon.
  ///
  /// The last step is a long one. What the player has passed already is not needed any more.
  ///
  /// - Parameter isBackwards: `Bool`. The direction.
  /// - Throws: `any Error`. If the film cannot be opened.
  @Test(arguments: [false, true]) func everythingComesInTheRightOrder(
    isBackwards: Bool
  ) async throws {
    let (disk, _, storage) = try await film()
    let pieces = storage.pieces.map(\.bytes)
    try #require(pieces.count == 12)
    let reader = ReadAhead(from: Task { storage }, isBackwards: isBackwards)
    let start = disk.reads.count
    let steps: [(ClosedRange<Double>, [Int])] = [
      (1.5...3.5, [1, 2, 3]), (2...3.9, []), (2.5...4.5, [4]), (8...9.5, [8, 9]),
      (11...20, [11]), (12...24, []),
    ]
    var expected: [Range<Int>] = []
    for (seconds, numbers) in steps {
      let mirrored = (12 - seconds.upperBound)...(12 - seconds.lowerBound)
      reader.follow(period(isBackwards ? mirrored : seconds))
      expected += numbers.map { pieces[isBackwards ? 11 - $0 : $0] }
      while disk.reads.count < start + expected.count {
        try await Task.sleep(for: .milliseconds(1))
      }
      try await Task.sleep(for: .milliseconds(10))
      #expect(Array(disk.reads.dropFirst(start)) == expected, "\(seconds)")
    }
  }

  /// `thePlayerGetsItsTurn()` fails if several pieces are asked for at the same time, if a bad spot
  /// ends everything, or if the disk goes on working for a film that is not played any more.
  @Test func thePlayerGetsItsTurn() async throws {
    let (disk, file, storage) = try await film()
    var reader: ReadAhead? = ReadAhead(from: Task { storage }, isBackwards: false)
    let start = disk.reads.count
    file.fallAsleep()
    for end in [2.0, 5] {
      reader?.follow(period(0...end))
      while file.waitingCount == 0 { try await Task.sleep(for: .milliseconds(1)) }
      try await Task.sleep(for: .milliseconds(10))
      #expect(file.waitingCount == 1)
    }
    file.wakeUp(with: .unreadable(.ioError))
    while disk.reads.count < start + 4 { try await Task.sleep(for: .milliseconds(1)) }
    #expect(Array(disk.reads.dropFirst(start)) == storage.pieces[1..<5].map(\.bytes))
    file.fallAsleep()
    reader?.follow(period(5...12))
    while file.waitingCount == 0 { try await Task.sleep(for: .milliseconds(1)) }
    reader = nil
    file.answerOne()
    try await Task.sleep(for: .milliseconds(20))
    #expect(file.waitingCount == 0 && disk.reads.count == start + 4)
  }
}
