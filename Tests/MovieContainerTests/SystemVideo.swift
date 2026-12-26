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
/// shown, and every picture is shown wider than it is stored.
enum SystemVideo {
  /// `write(to:fragments:lengths:details:turn:)` writes the video.
  ///
  /// - Parameters:
  ///   - place: `URL`. Where the file is written. Its extension decides between MOV and MP4.
  ///   - fragments: `Int`. Zero for a finished file. Otherwise the file is as a crash leaves it:
  ///     the first second is in the index, and each fragment after it describes one more.
  ///   - lengths: `[CMTimeValue]`. How long the pictures last, in parts of 1/30,000 s. After the
  ///     last one it starts again with the first.
  ///   - details: `[AVMetadataIdentifier: String]`. What the file says about itself.
  ///   - turn: `CGAffineTransform`. How the pictures are turned when they are shown.
  /// - Throws: An error from the Mac if the video cannot be written.
  static func write(
    to place: URL, fragments: Int, lengths: [CMTimeValue] = [1001],
    details: [AVMetadataIdentifier: String] = [:], turn: CGAffineTransform = .identity
  ) async throws {
    let isInterrupted = fragments > 0
    let output =
      isInterrupted ? place.deletingPathExtension().appendingPathExtension("part") : place
    let writer = try AVAssetWriter(
      outputURL: output, fileType: place.pathExtension == "mov" ? .mov : .mp4)
    writer.movieFragmentInterval = isInterrupted ? CMTime(value: 1, timescale: 1) : .invalid
    writer.metadata = details.map(item)
    var wide = CMFormatDescription.Extensions()
    wide[.pixelAspectRatio] = .pixelAspectRatio(horizontalSpacing: 4, verticalSpacing: 3)
    let format = try CMFormatDescription(
      videoCodecType: .jpeg, width: 64, height: 48, extensions: wide)
    let input = AVAssetWriterInput(
      mediaType: .video, outputSettings: nil, sourceFormatHint: format)
    input.mediaTimeScale = 30_000
    input.transform = turn
    let receiver = writer.inputReceiver(for: input)
    try writer.start()
    writer.startSession(atSourceTime: .zero)
    for number in 0..<fragments * 30 + 40 {
      try await receiver.append(picture(number, lengths: lengths, format: format))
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

  /// `item(_:_:)` creates one fact about the video.
  ///
  /// - Parameters:
  ///   - identifier: `AVMetadataIdentifier`. What the text is about. It also decides in which of
  ///     several ways macOS writes it.
  ///   - text: `String`. The text.
  /// - Returns: `AVMetadataItem`. The fact, in no special language.
  private static func item(_ identifier: AVMetadataIdentifier, _ text: String) -> AVMetadataItem {
    let item = AVMutableMetadataItem()
    item.identifier = identifier
    item.value = text as NSString
    item.dataType = kCMMetadataBaseDataType_UTF8 as String
    item.extendedLanguageTag = "und"
    return item
  }

  /// `picture(_:lengths:format:)` creates one picture.
  ///
  /// - Parameters:
  ///   - number: `Int`. When it is stored. The order within each group of four pictures is 0, 3, 1
  ///     and 2.
  ///   - lengths: `[CMTimeValue]`. How long the pictures last.
  ///   - format: `CMFormatDescription`. The format that the file states.
  /// - Returns: `CMReadySampleBuffer<CMSampleBuffer.DynamicContent>`. Between 100 and 999 bytes.
  private static func picture(
    _ number: Int, lengths: [CMTimeValue], format: CMFormatDescription
  ) -> CMReadySampleBuffer<CMSampleBuffer.DynamicContent> {
    let start = { (number: Int) in
      let clock = (0..<number).reduce(0) { $0 + lengths[$1 % lengths.count] }
      return CMTime(value: clock, timescale: 30_000)
    }
    let bytes = Data(repeating: UInt8(number % 251), count: 100 + number * 37 % 900)
    let timing = CMSampleTimingInfo(
      duration: CMTime(value: lengths[number % lengths.count], timescale: 30_000),
      presentationTimeStamp: start(number / 4 * 4 + [1, 4, 2, 3][number % 4]),
      decodeTimeStamp: start(number))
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
