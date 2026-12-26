// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

public import AVFoundation
public import CoreVideo

/// `TestFilm` lets macOS write a real video.
///
/// ## Purpose
///
/// Shows if we make the same of a video as Apple's player. Nothing in the file is our own work, and
/// its pictures can be decoded.
public struct TestFilm: Sendable {
  /// `pixel` is the shape of a pixel on the screen.
  ///
  /// `SIMD2<Int>`. Its width and its height in any unit. A square if nothing else is chosen.
  public var pixel = SIMD2(1, 1)

  /// `part` is the part of the pictures that shall be seen.
  ///
  /// `CGRect?`. In points, from the upper left corner. `nil` for everything.
  public var part: CGRect?

  /// `turn` tells how the pictures are turned on the screen.
  ///
  /// `CGAffineTransform`. Not at all if nothing else is chosen.
  public var turn = CGAffineTransform.identity

  /// `init()` describes a video from an ordinary camera.
  public init() {}

  /// `write(_:to:)` writes the video.
  ///
  /// - Parameters:
  ///   - picture: `CVReadOnlyPixelBuffer`. The only picture of the video.
  ///   - place: `URL`. Where the file is written. It will be a MOV file.
  /// - Throws: `any Error`. If this Mac cannot write it.
  public func write(_ picture: CVReadOnlyPixelBuffer, to place: URL) async throws {
    let size = CGSize(width: picture.size.width, height: picture.size.height)
    let part = part ?? CGRect(origin: .zero, size: size)
    let writer = try AVAssetWriter(outputURL: place, fileType: .mov)
    let input = AVAssetWriterInput(
      mediaType: .video,
      outputSettings: [
        AVVideoCodecKey: AVVideoCodecType.hevc, AVVideoWidthKey: size.width,
        AVVideoHeightKey: size.height,
        AVVideoCompressionPropertiesKey: [AVVideoAverageBitRateKey: 50_000_000],
        AVVideoPixelAspectRatioKey: [
          AVVideoPixelAspectRatioHorizontalSpacingKey: pixel.x,
          AVVideoPixelAspectRatioVerticalSpacingKey: pixel.y,
        ],
        AVVideoCleanApertureKey: [
          AVVideoCleanApertureWidthKey: part.width, AVVideoCleanApertureHeightKey: part.height,
          AVVideoCleanApertureHorizontalOffsetKey: part.midX - size.width / 2,
          AVVideoCleanApertureVerticalOffsetKey: part.midY - size.height / 2,
        ],
      ])
    input.transform = turn
    let receiver = writer.inputPixelBufferReceiver(for: input, pixelBufferAttributes: nil)
    try writer.start()
    writer.startSession(atSourceTime: .zero)
    try await receiver.append(picture, with: .zero)
    receiver.finish()
    writer.endSession(atSourceTime: CMTime(value: 1, timescale: 30))
    await writer.finishWriting()
    if let error = writer.error { throw error }
  }
}
