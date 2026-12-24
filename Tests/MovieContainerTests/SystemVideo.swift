// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import AVFoundation
import OverlayFoundation

@testable import MovieContainer

/// `SystemVideo` lets macOS write a small video.
///
/// ## Purpose
///
/// Our own files could hide a fault, because we would make the same mistake twice. The pictures are
/// invented bytes, so no encoder is needed. Every fourth picture is stored earlier than it is
/// shown.
enum SystemVideo {
  /// `write(to:fragments:)` writes the video.
  ///
  /// - Parameters:
  ///   - place: `URL`. Where the file is written. Its extension decides between MOV and MP4.
  ///   - fragments: `Int`. Zero for a finished file. Otherwise the file is as a crash leaves it:
  ///     the first second is in the index, and each fragment after it describes one more.
  /// - Throws: An error from the Mac if the video cannot be written.
  static func write(to place: URL, fragments: Int) async throws {
    let isInterrupted = fragments > 0
    let output =
      isInterrupted ? place.deletingPathExtension().appendingPathExtension("part") : place
    let writer = try AVAssetWriter(
      outputURL: output, fileType: place.pathExtension == "mov" ? .mov : .mp4)
    writer.movieFragmentInterval = isInterrupted ? CMTime(value: 1, timescale: 1) : .invalid
    let format = try CMFormatDescription(videoCodecType: .jpeg, width: 64, height: 64)
    let input = AVAssetWriterInput(
      mediaType: .video, outputSettings: nil, sourceFormatHint: format)
    input.mediaTimeScale = 30_000
    let receiver = writer.inputReceiver(for: input)
    try writer.start()
    writer.startSession(atSourceTime: .zero)
    for number in 0..<fragments * 30 + 40 {
      try await receiver.append(picture(number, format: format))
    }
    if isInterrupted {
      while try await count(in: output) < fragments {
        try await Task.sleep(for: .milliseconds(1))
      }
      try FileManager.default.copyItem(at: output, to: place)
      writer.cancelWriting()
    } else {
      receiver.finish()
      await writer.finishWriting()
    }
  }

  /// `picture(_:format:)` creates one picture.
  ///
  /// - Parameters:
  ///   - number: `Int`. When it is stored. The order within each group of four pictures is 0, 3, 1
  ///     and 2.
  ///   - format: `CMFormatDescription`. The format that the file states.
  /// - Returns: `CMReadySampleBuffer<CMSampleBuffer.DynamicContent>`. Between 100 and 999 bytes.
  private static func picture(
    _ number: Int, format: CMFormatDescription
  ) -> CMReadySampleBuffer<CMSampleBuffer.DynamicContent> {
    let shown = number / 4 * 4 + [1, 4, 2, 3][number % 4]
    let bytes = Data(repeating: UInt8(number % 251), count: 100 + number * 37 % 900)
    let timing = CMSampleTimingInfo(
      duration: CMTime(value: 1001, timescale: 30_000),
      presentationTimeStamp: CMTime(value: CMTimeValue(shown * 1001), timescale: 30_000),
      decodeTimeStamp: CMTime(value: CMTimeValue(number * 1001), timescale: 30_000))
    let sample = CMReadySampleBuffer(
      dataBuffer: CMReadOnlyDataBlockBuffer(bytes), formatDescription: format,
      sampleProperties: [CMSampleBuffer.SampleProperties(size: bytes.count, timing: timing)])
    return CMReadySampleBuffer(sample)
  }

  /// `count(in:)` counts the fragments that have reached the disk.
  ///
  /// - Parameter place: `URL`. The file that is being written.
  /// - Returns: `Int`. Zero as long as the file has no index.
  /// - Throws: `FileError`. If the file cannot be opened.
  private static func count(in place: URL) async throws -> Int {
    let movie = try? await MovieFile(DiskFile(place))
    return movie?.outerBoxes.count { $0.type == "moof" } ?? 0
  }
}
