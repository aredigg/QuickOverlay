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
public struct TestFilm: Hashable, Sendable {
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

  /// `starts` tells when each picture appears.
  ///
  /// `[Int64]`. In parts of a second, as in ``timescale``. Only one picture if nothing else is
  /// chosen.
  public var starts: [Int64] = [0]

  /// `shown` is the part of the film that is seen.
  ///
  /// `Range<Int64>`. In the same parts of a second. Pictures before it stay in the file, but are
  /// cut off. If the first picture appears later, the film starts with a pause. With `Int64.max` as
  /// its end, pictures and sound end when they have to, not at the same time.
  public var shown: Range<Int64> = 0..<3000

  /// `tones` are what is heard.
  ///
  /// `[TestTone]`. All at the same time. A silent film has none.
  public var tones: [TestTone] = []

  /// `groupLength` is how many pictures depend on each other.
  ///
  /// `Int`. The first one of each group is stored completely. All others only store what has
  /// changed.
  public var groupLength = 60

  /// `timescale` is how many parts a second has.
  ///
  /// `Int32`. The usual frame rates are whole numbers of them.
  public static let timescale: Int32 = 90_000

  /// `init()` describes a video from an ordinary camera.
  public init() {}

  /// `write(_:to:)` writes the video.
  ///
  /// The sound is written first. macOS would otherwise wait for it from time to time.
  ///
  /// - Parameters:
  ///   - pictures: `[CVReadOnlyPixelBuffer]`. One for each of ``starts``.
  ///   - place: `URL`. Where the file is written. It will be a MOV file.
  /// - Throws: `any Error`. If this Mac cannot write it.
  public func write(_ pictures: [CVReadOnlyPixelBuffer], to place: URL) async throws {
    let writer = try AVAssetWriter(outputURL: place, fileType: .mov)
    writer.movieTimeScale = 1000
    let input = AVAssetWriterInput(mediaType: .video, outputSettings: settings(for: pictures[0]))
    input.transform = turn
    input.mediaTimeScale = Self.timescale
    let receiver = writer.inputPixelBufferReceiver(for: input, pixelBufferAttributes: nil)
    var sounds: [AVAssetWriterInput.SampleBufferReceiver] = []
    for tone in tones {
      let input = AVAssetWriterInput(
        mediaType: .audio, outputSettings: nil, sourceFormatHint: try tone.description())
      input.marksOutputTrackAsEnabled = tone.isEnabled
      sounds.append(writer.inputReceiver(for: input))
    }
    try writer.start()
    writer.startSession(atSourceTime: Self.time(shown.lowerBound))
    for (sound, tone) in zip(sounds, tones) {
      try await sound.append(tone.samples())
      sound.finish()
    }
    for (picture, start) in zip(pictures, starts) {
      try await receiver.append(picture, with: Self.time(start))
    }
    receiver.finish()
    if shown.upperBound < .max { writer.endSession(atSourceTime: Self.time(shown.upperBound)) }
    await writer.finishWriting()
    if let error = writer.error { throw error }
  }

  /// `settings(for:)` tells macOS how to encode the pictures.
  ///
  /// - Parameter picture: `CVReadOnlyPixelBuffer`. The first one. All others are as large.
  /// - Returns: `[String: Any]`. In the form that `AVAssetWriterInput` needs.
  private func settings(for picture: CVReadOnlyPixelBuffer) -> [String: Any] {
    let size = CGSize(width: picture.size.width, height: picture.size.height)
    let part = part ?? CGRect(origin: .zero, size: size)
    return [
      AVVideoCodecKey: AVVideoCodecType.hevc, AVVideoWidthKey: size.width,
      AVVideoHeightKey: size.height,
      AVVideoCompressionPropertiesKey: [
        AVVideoAverageBitRateKey: 50_000_000, AVVideoMaxKeyFrameIntervalKey: groupLength,
      ],
      AVVideoPixelAspectRatioKey: [
        AVVideoPixelAspectRatioHorizontalSpacingKey: pixel.x,
        AVVideoPixelAspectRatioVerticalSpacingKey: pixel.y,
      ],
      AVVideoCleanApertureKey: [
        AVVideoCleanApertureWidthKey: part.width, AVVideoCleanApertureHeightKey: part.height,
        AVVideoCleanApertureHorizontalOffsetKey: part.midX - size.width / 2,
        AVVideoCleanApertureVerticalOffsetKey: part.midY - size.height / 2,
      ],
    ]
  }

  /// `time(_:)` writes a moment as macOS needs it.
  ///
  /// - Parameter count: `Int64`. In parts of a second, as in ``timescale``.
  /// - Returns: `CMTime`. The same moment.
  private static func time(_ count: Int64) -> CMTime {
    CMTime(value: count, timescale: timescale)
  }
}
