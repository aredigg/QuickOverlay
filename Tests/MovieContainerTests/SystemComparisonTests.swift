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
      let last = try #require(VideoTime(try await other.load(.timeRange).end)).nanoseconds
      #expect((last - 1...last + 1).contains(Int64(movie.length / .nanoseconds(1))))

      let segment = try #require(track.segments.first)
      let mapping = try #require(try await other.load(.segments).last?.timeMapping)
      #expect(track.segments.count == 1)
      #expect(segment.track.lowerBound.nanoseconds == VideoTime(mapping.source.start)?.nanoseconds)
      #expect(segment.video.lowerBound == VideoTime(mapping.target.start))
      let end = try #require(VideoTime(mapping.source.end)).nanoseconds
      #expect(abs(segment.track.upperBound.nanoseconds - end) <= 1)
    }
  }

  /// `picturesAppearAtTheSameTime(name:fragments:)` fails if the app expects a picture at another
  /// moment than Apple's player shows it, in a video whose pictures do not last equally long.
  ///
  /// macOS rounds the start of the first part, so all times may differ by one nanosecond.
  ///
  /// - Parameters:
  ///   - name: `String`. The name of the file.
  ///   - fragments: `Int`. Zero for a finished file. Otherwise the recording was stopped by a
  ///     crash.
  /// - Throws: An error from the Mac if the video cannot be written or read.
  @Test(arguments: ["video.mov", "video.mp4"], [0, 2])
  func picturesAppearAtTheSameTime(name: String, fragments: Int) async throws {
    try await TemporaryFolder.use { folder in
      let place = folder.appending(path: name)
      try await SystemVideo.write(
        to: place, fragments: fragments, lengths: [1001, 500, 2002, 250, 9000, 1001, 777])
      let track = try #require(try await MovieFile(DiskFile(place)).tracks.first)
      let segment = try #require(track.segments.first)
      let times = try #require(
        PictureTimes([(track, track.segments)], end: segment.video.upperBound))

      let other = try #require(try await AVURLAsset(url: place).load(.tracks).first)
      let mapping = try #require(try await other.load(.segments).last?.timeMapping)
      let cursor = try #require(other.makeSampleCursor(presentationTimeStamp: mapping.source.start))
      var expected: [VideoTime] = []
      repeat {
        let shown = cursor.presentationTimeStamp - mapping.source.start + mapping.target.start
        expected.append(try #require(VideoTime(shown)))
      } while cursor.stepInPresentationOrder(byCount: 1) == 1
      #expect(times.starts.count == expected.count && expected.count >= 40)
      for (start, expected) in zip(times.starts, expected) {
        #expect(abs(start.nanoseconds - expected.nanoseconds) <= 1)
      }
    }
  }

  /// `detailsAreTheSame(name:facts:camera:)` fails if a video has another date, place, size or
  /// frame rate than in Apple's programs.
  ///
  /// - Parameters:
  ///   - name: `String`. The name of the file.
  ///   - facts: `[AVMetadataIdentifier]`. How macOS writes date, place, maker and model. There are
  ///     three ways. In MP4 files it leaves out the camera.
  ///   - camera: `String?`. The camera that we should find.
  /// - Throws: An error from the Mac if the video cannot be written or read.
  @Test(
    arguments: [
      (
        "video.mov",
        [
          .quickTimeMetadataCreationDate, .quickTimeMetadataLocationISO6709,
          .quickTimeMetadataMake, .quickTimeMetadataModel,
        ], "Maker Model"
      ),
      (
        "video.mov",
        [
          .quickTimeUserDataCreationDate, .quickTimeUserDataLocationISO6709,
          .quickTimeUserDataMake, .quickTimeUserDataModel,
        ], "Maker Model"
      ),
      ("video.mp4", [.quickTimeMetadataCreationDate, .quickTimeMetadataLocationISO6709], nil),
      ("video.mov", [], nil), ("video.mp4", [], nil),
    ] as [(String, [AVMetadataIdentifier], String?)])
  func detailsAreTheSame(
    name: String, facts: [AVMetadataIdentifier], camera: String?
  ) async throws {
    try await TemporaryFolder.use { folder in
      let place = folder.appending(path: name)
      let texts = ["2026-07-24T14:03:12+0200", "+59.9139-010.7522/", "Maker", "Model"]
      try await SystemVideo.write(
        to: place, fragments: 0, details: Dictionary(uniqueKeysWithValues: zip(facts, texts)),
        turn: CGAffineTransform(rotationAngle: .pi / 2))
      let movie = try await MovieFile(DiskFile(place))
      let asset = AVURLAsset(url: place)

      let date = try #require(try await asset.load(.creationDate)?.load(.dateValue))
      #expect(movie.details.date?.time == ClockTime(date))
      #expect(movie.details.date?.offset == (facts.isEmpty ? nil : .seconds(7200)))
      #expect(movie.details.camera == camera)
      let distance = movie.details.place.map {
        max(abs($0.latitude - 59.9139), abs($0.longitude + 10.7522))
      }
      #expect(facts.isEmpty ? distance == nil : distance ?? 1 < 0.0001)

      let picture = try #require(movie.tracks.first?.picture)
      let track = try #require(try await asset.load(.tracks).first)
      let (size, turn, rate) = try await track.load(
        .naturalSize, .preferredTransform, .nominalFrameRate)
      let shown = CGRect(origin: .zero, size: size).applying(turn).size
      #expect(picture.width == Int(shown.width.rounded()) && picture.width == 48)
      #expect(picture.height == Int(shown.height.rounded()) && picture.height == 85)
      #expect(abs((picture.rate?.perSecond ?? 0) - Double(rate)) < 0.001)
    }
  }

  /// `inventedVideosAreRealOnes()` fails if macOS does not find the pictures in a file that our
  /// tests have written, because then our tests would prove nothing.
  @Test func inventedVideosAreRealOnes() async throws {
    var video = TestVideo()
    video.add(
      (1...20).map { [UInt8](repeating: 7, count: $0) }, lasting: 1001,
      as: .pictures(width: 64, height: 48))
    video.add([[1, 2, 3, 4]], lasting: 1000, as: TestTrack())
    try await TemporaryFolder.use { folder in
      let place = folder.appending(path: "video.mp4")
      try Data(video.bytes).write(to: place)
      let movie = try await MovieFile(DiskFile(place))
      var problems = movie.problems
      let samples = movie.tracks.map { $0.samples(noting: &problems) }
      #expect(samples.map(\.count) == [20, 1] && problems == [])
      #expect(try await movie.file.bytes(in: samples[1][0].range) == [1, 2, 3, 4])
      let track = try #require(try await AVURLAsset(url: place).load(.tracks).first)
      try compare(samples[0], with: track)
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
