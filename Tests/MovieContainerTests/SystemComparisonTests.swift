// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import AVFoundation
import OverlayFoundation
import TestSupport
import Testing

@testable import MovieContainer

/// `SystemComparisonTests` guards that we find the same in a video as macOS does.
///
/// The videos are written by macOS too, so neither side is our own work.
@Suite(.timeLimit(.minutes(1))) struct SystemComparisonTests {
  /// `compare(_:with:)` checks the place and the time of every picture.
  ///
  /// - Parameters:
  ///   - samples: `[MovieSample]`. What we found.
  ///   - track: `AVAssetTrack`. The same track, as macOS sees it.
  /// - Throws: An error if macOS finds no pictures.
  private func compare(_ samples: [MovieSample], with track: AVAssetTrack) throws {
    let cursor = try #require(track.makeSampleCursorAtFirstSampleInDecodeOrder())
    for sample in samples {
      let range = cursor.currentSampleStorageRange
      #expect(sample.range == Int(range.offset)..<Int(range.offset + range.length))
      let shown = VideoTime(cursor.presentationTimeStamp)?.nanoseconds
      #expect(sample.time.lowerBound.nanoseconds == shown)
      _ = cursor.stepInDecodeOrder(byCount: 1)
    }
    #expect(cursor.stepInDecodeOrder(byCount: 1) == 0)
  }

  /// `everySampleIsTheSame(name:fragments:)` fails if a picture is found in another place, or shown
  /// at another time, than in Apple's player.
  ///
  /// The end is a sum of two times that are rounded, so it may differ by one nanosecond.
  ///
  /// - Parameters:
  ///   - name: `String`. The name of the file.
  ///   - fragments: `Int`. Zero for a finished file. Otherwise the recording was stopped by a
  ///     crash.
  /// - Throws: An error from the Mac if the video cannot be written or read.
  @Test(arguments: ["video.mov", "video.mp4"], [0, 2])
  func everySampleIsTheSame(name: String, fragments: Int) async throws {
    try await TemporaryFolder.use { folder in
      let place = folder.appending(path: name)
      try await SystemVideo.write(to: place, fragments: fragments)
      let movie = try await MovieFile(DiskFile(place))
      let track = try #require(movie.tracks.first)
      var problems = movie.problems
      let samples = track.samples(noting: &problems)
      #expect(samples.count == (fragments == 0 ? 40 : 90))
      #expect(problems.allSatisfy { $0 == .incomplete })
      #expect(movie.outerBoxes.count { $0.type == "moof" } == fragments)
      let other = try #require(try await AVURLAsset(url: place).load(.tracks).first)
      try compare(samples, with: other)

      let segment = try #require(track.segments.first)
      let mapping = try #require(try await other.load(.segments).last?.timeMapping)
      #expect(track.segments.count == 1)
      #expect(segment.track.lowerBound.nanoseconds == VideoTime(mapping.source.start)?.nanoseconds)
      #expect(segment.video.lowerBound == VideoTime(mapping.target.start))
      let end = try #require(VideoTime(mapping.source.end)).nanoseconds
      #expect(abs(segment.track.upperBound.nanoseconds - end) <= 1)
    }
  }

  /// `lostFragmentsAreTreatedTheSame(_:pictures:)` fails if telemetry does not fit to the pictures
  /// that Apple's player shows after a part of a recording was lost.
  ///
  /// - Parameters:
  ///   - lost: `Int`. Which one of three fragments is overwritten, counted from zero.
  ///   - pictures: `Int`. How many are left. Apple's player gives up if one is missing in between.
  /// - Throws: An error from the Mac if the video cannot be written or read.
  @Test(arguments: [(0, 90), (1, 60), (2, 90)])
  func lostFragmentsAreTreatedTheSame(_ lost: Int, pictures: Int) async throws {
    try await TemporaryFolder.use { folder in
      let place = folder.appending(path: "video.mov")
      try await SystemVideo.write(to: place, fragments: 3)
      let fragments = try await MovieFile(DiskFile(place)).outerBoxes.filter { $0.type == "moof" }
      let handle = try FileHandle(forWritingTo: place)
      try handle.seek(toOffset: UInt64(fragments[lost].content.lowerBound - 4))
      try handle.write(contentsOf: [UInt8]("free".utf8))
      try handle.close()

      let movie = try await MovieFile(DiskFile(place))
      var problems = movie.problems
      let samples = try #require(movie.tracks.first).samples(noting: &problems)
      #expect(samples.count == pictures)
      try compare(samples, with: try #require(try await AVURLAsset(url: place).load(.tracks).first))
    }
  }
}
