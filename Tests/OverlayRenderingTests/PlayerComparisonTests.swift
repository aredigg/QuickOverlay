// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import AVFoundation
import MovieContainer
import OverlayFoundation
import OverlayModel
import OverlayRendering
import TestSupport
import Testing

/// `PlayerComparisonTests` guards that a video looks the same as in Apple's player.
///
/// The videos are written and decoded by macOS. Only what is between the file and the finished
/// picture is our own work.
///
/// One video comes after the other. Reading a video blocks a thread of Swift, and if all of them
/// are blocked, macOS cannot decode anything.
@Suite(.serialized, .timeLimit(.minutes(1))) struct PlayerComparisonTests {
  /// `films` holds every way in which a file can turn, crop and stretch its pictures.
  ///
  /// `[TestFilm]`. The sizes on the screen are whole numbers, because macOS rounds them in several
  /// ways. Pixels are never narrow: when macOS makes an image of such a video, it moves everything
  /// by up to half a pixel. The player does not do that, and neither do we.
  private static let films: [TestFilm] = {
    var films: [TestFilm] = []
    func add(
      turn: CGAffineTransform = .identity, pixel: SIMD2<Int> = [1, 1], part: CGRect? = nil
    ) {
      var film = TestFilm()
      (film.turn, film.pixel, film.part) = (turn, pixel, part)
      films.append(film)
    }
    let part = CGRect(x: 48, y: 20, width: 240, height: 160)
    for (a, b, c, d) in [
      (1.0, 0.0, 0.0, 1.0), (0, 1, -1, 0), (-1, 0, 0, -1), (0, -1, 1, 0), (-1, 0, 0, 1),
      (1, 0, 0, -1), (0, 1, 1, 0), (0, -1, -1, 0), (0, 0.5, -3, 0), (0.001, 1, -1, 0),
      (0.8, 0.6, -0.6, 0.8), (1, 0, 0.3, 1),
    ] {
      add(turn: CGAffineTransform(a: a, b: b, c: c, d: d, tx: 0, ty: 0))
    }
    add(pixel: [5, 4])
    add(part: part)
    add(turn: CGAffineTransform(rotationAngle: .pi / 2), pixel: [4, 3], part: part)
    return films
  }()

  /// `decoded(_:)` reads the first picture of a video.
  ///
  /// - Parameter asset: `AVURLAsset`. The video.
  /// - Returns: `CVReadOnlyPixelBuffer`. The picture as it is stored.
  /// - Throws: `any Error`. If macOS cannot decode it.
  private func decoded(_ asset: AVURLAsset) async throws -> CVReadOnlyPixelBuffer {
    let reader = try AVAssetReader(asset: asset)
    let output = AVAssetReaderTrackOutput(
      track: try #require(try await asset.loadTracks(withMediaType: .video).first),
      outputSettings: [
        kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange,
        kCVPixelBufferMetalCompatibilityKey as String: true,
      ])
    let provider = reader.outputProvider(for: output)
    try reader.start()
    while let sample = try await provider.next() {
      if case .pixelBuffer(let picture) = sample.content { return picture }
    }
    throw CVError.invalidArgument
  }

  /// `videosLookLikeInApplesPlayer(film:)` fails if a video lies on its side, is mirrored or
  /// squeezed, or shows edges that nobody shall see.
  ///
  /// The brightness goes up and down in waves, so a difference of half a point would be found. The
  /// tints are different in every corner. Apple's image only has 256 steps for each color, which
  /// must be allowed.
  ///
  /// - Parameter film: `TestFilm`. How the file describes its picture.
  /// - Throws: `any Error`. If this Mac cannot write, read or draw it.
  @Test(arguments: films) func videosLookLikeInApplesPlayer(film: TestFilm) async throws {
    let picture = try TestFootage().picture(width: 320, height: 192) { x, y in
      let waves = sin(Double(x) * .pi / 8) + sin(Double(y) * .pi / 6)
      return 0.45 + 0.12 * waves + 0.12 * Double(x) / 320
    } tints: { x, y in
      [0.16 * Double(x) / 160 - 0.08, 0.16 * Double(y) / 96 - 0.08]
    }
    try await TemporaryFolder.use { folder in
      let place = folder.appending(path: "video.mov")
      try await film.write([picture], to: place)
      let format = try #require(try await MovieFile(DiskFile(place)).tracks.first?.picture)
      let asset = AVURLAsset(url: place)
      let generator = AVAssetImageGenerator(asset: asset)
      generator.appliesPreferredTrackTransform = true
      let image = try await generator.image(at: .zero).image
      #expect(format.width == image.width && format.height == image.height)

      let size = try #require(PictureSize(width: format.width, height: format.height))
      let renderer = try FrameRenderer(on: try await GraphicsProcessor())
      let drawn = try await renderer.picture(
        of: DisplayList(), over: try VideoPicture(decoded(asset), framing: format.framing),
        size: size)
      let apple = try AppleLight(of: image)
      var worst: Float = 0
      for y in 0..<size.height {
        for x in 0..<size.width {
          let found = SIMD4<Float>(drawn.pixel(x: x, y: y))
          worst = max(worst, abs(found - apple.pixel(x: x, y: y)).max())
        }
      }
      #expect(worst < 0.02)
    }
  }
}
