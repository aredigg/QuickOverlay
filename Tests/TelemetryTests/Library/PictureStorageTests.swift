// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import MovieContainer
import OverlayFoundation
import TestSupport
import Testing

@testable import Telemetry

/// `PictureStorageTests` guards that the right part of a file is read for each moment.
@Suite struct PictureStorageTests {
  /// `piecesAreLargeAndInOrder(size:expected:)` fails if a hard disk must go to many places for a
  /// few pictures, if a piece is so large that the player has to wait, or if it belongs to another
  /// time.
  ///
  /// The recording has two files. All pictures last for half a second. The first file has six of
  /// them, but only the second to the fifth one are seen. The second file has three. In between,
  /// there is one without pictures, which lasts for a second.
  ///
  /// - Parameters:
  ///   - size: `Int`. How many bytes a piece can have. Each picture has ten.
  ///   - expected: `[(time: ClosedRange<Int64>, file: Int, pictures: ClosedRange<Int>)]`. When each
  ///     piece is seen, in tenths of a second, in which file it is, and its pictures.
  /// - Throws: `any Error`. If an invented video is damaged.
  @Test(
    arguments: [
      (29, [(0...10, 0, 1...2), (10...20, 0, 3...4), (30...40, 2, 0...1), (40...45, 2, 2...2)]),
      (30, [(0...15, 0, 1...3), (15...20, 0, 4...4), (30...45, 2, 0...2)]),
      (1000, [(0...20, 0, 1...4), (30...45, 2, 0...2)]),
    ] as [(Int, [(ClosedRange<Int64>, Int, ClosedRange<Int>)])])
  func piecesAreLargeAndInOrder(
    size: Int, expected: [(time: ClosedRange<Int64>, file: Int, pictures: ClosedRange<Int>)]
  ) async throws {
    var cut = TestTrack.pictures(width: 1920, height: 1080)
    cut.edits = .table("elst", [1, 2000, 15_000, 0x1_0000])
    let plans = [(6, cut), (0, cut), (3, .pictures(width: 1920, height: 1080))]
    var (files, videos): ([MemoryFile], [RecordedVideo]) = ([], [])
    for (count, track) in plans {
      var video = TestVideo()
      video.add([[0]], lasting: 1000, as: TestTrack())
      if count > 0 {
        let pictures = (0..<count).map { [UInt8](repeating: UInt8($0), count: 10) }
        video.add(pictures, lasting: 15_000, as: track)
      }
      let file = MemoryFile(video.bytes)
      files.append(file)
      videos.append(try await RecordedVideo(file))
    }
    let storage = await PictureStorage(of: JoinedVideo(videos), largestPiece: size)
    try #require(storage.pieces.count == expected.count)
    for (piece, expected) in zip(storage.pieces, expected) {
      let times = [expected.time.lowerBound, expected.time.upperBound].map {
        VideoTime(nanoseconds: $0 * 100_000_000)
      }
      #expect(piece.time == times[0]..<times[1])
      var problems: [FileError] = []
      let places = videos[expected.file].pictures?.samples(noting: &problems).map(\.range) ?? []
      let (first, last) = (expected.pictures.lowerBound, expected.pictures.upperBound)
      try await piece.read()
      #expect(files[expected.file].reads.last == places[first].lowerBound..<places[last].upperBound)
    }
  }
}
