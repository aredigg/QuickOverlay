// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import AVFoundation

/// `SmallVideo` writes videos that every player can show.
///
/// ## Purpose
///
/// Tests inside the app work with real files, as the user does.
enum SmallVideo {
  /// `write(_:to:)` writes some videos into a new folder.
  ///
  /// - Parameters:
  ///   - names: `[String]`. The names of the videos, with their endings. Each video is one second
  ///     long, has ten pictures, and has its name as its title. Without the title, two of them
  ///     could be the same.
  ///   - folder: `URL`. The folder. It must not exist yet.
  /// - Throws: An error from the Mac if a file cannot be written.
  static func write(_ names: [String], to folder: URL) async throws {
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    let size = CVImageSize(width: 320, height: 180)
    let format = CVPixelFormatType(rawValue: kCVPixelFormatType_32BGRA)
    let picture = try CVMutablePixelBuffer(
      CVPixelBufferCreationAttributes(pixelFormatType: format, size: size))
    let shown = CVReadOnlyPixelBuffer(picture)
    for name in names {
      let writer = try AVAssetWriter(outputURL: folder.appending(path: name), fileType: .mp4)
      let input = AVAssetWriterInput(
        mediaType: .video,
        outputSettings: [
          AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: size.width,
          AVVideoHeightKey: size.height,
        ])
      let title = AVMutableMetadataItem()
      title.identifier = .commonIdentifierTitle
      title.value = name as NSString
      writer.metadata = [title]
      let receiver = writer.inputPixelBufferReceiver(for: input, pixelBufferAttributes: nil)
      try writer.start()
      writer.startSession(atSourceTime: .zero)
      for number in 0..<10 {
        try await receiver.append(shown, with: CMTime(value: CMTimeValue(number), timescale: 10))
      }
      receiver.finish()
      writer.endSession(atSourceTime: CMTime(value: 1, timescale: 1))
      await writer.finishWriting()
    }
  }
}
