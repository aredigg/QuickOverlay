// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import AVFoundation
import Foundation
import OverlayFoundation
import TestSupport
import Testing

@testable import MovieContainer

/// `BrokenVideoTests` guards that no damaged video can crash the app, stop it or fill the memory.
@Suite(.timeLimit(.minutes(1))) struct BrokenVideoTests {
  /// `brokenVideosAreHarmless(name:fragments:)` fails if damage in the index or in a fragment stops
  /// the app, or gives a picture outside of the file.
  ///
  /// 5,000 different files are made from each video that macOS wrote. The pictures are not damaged,
  /// because nobody reads them here.
  ///
  /// - Parameters:
  ///   - name: `String`. The name of the file.
  ///   - fragments: `Int`. Zero for a finished file.
  /// - Throws: `any Error`. If the video cannot be written.
  @Test(arguments: ["video.mov", "video.mp4"], [0, 2])
  func brokenVideosAreHarmless(name: String, fragments: Int) async throws {
    var bytes: [UInt8] = []
    try await TemporaryFolder.use { folder in
      let place = folder.appending(path: name)
      try await SystemVideo.write(
        to: place, fragments: fragments, details: [.quickTimeMetadataModel: "HERO9 Black"],
        turn: CGAffineTransform(rotationAngle: .pi / 2))
      bytes = [UInt8](try Data(contentsOf: place))
    }
    let parts = try await MovieFile(MemoryFile(bytes)).outerBoxes
      .filter { ["moov", "moof"].contains($0.type) }.map(\.content)
    var generator = SeededGenerator(seed: UInt64(fragments))
    var used = 0
    for number in 0..<5000 {
      let part = parts[number % parts.count]
      let file = MemoryFile(
        bytes[..<part.lowerBound] + Array(bytes[part]).broken(using: &generator)
          + bytes[part.upperBound...])
      guard let movie = try? await MovieFile(file) else { continue }
      var problems = movie.problems
      for track in movie.tracks {
        let samples = track.samples(noting: &problems)
        let isInside = samples.allSatisfy {
          $0.range.lowerBound >= 0 && $0.range.upperBound <= file.size
        }
        #expect(isInside)
        for sample in samples.suffix(100) {
          for segment in track.segments { _ = segment.videoTime(of: sample.time.lowerBound) }
        }
      }
      used += movie.tracks.isEmpty ? 0 : 1
    }
    #expect(used > 1000)
  }
}
