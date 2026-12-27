// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import CoreAudioTypes
import CoreMedia
import Foundation

/// `TestTone` is the sound of an invented video.
///
/// ## Purpose
///
/// It never changes, so its pitch tells from which video it comes.
public struct TestTone: Hashable, Sendable {
  /// `pitch` is how high the tone is.
  ///
  /// `Double`. In hertz.
  public let pitch: Double

  /// `length` is how long the tone lasts.
  ///
  /// `Double`. In seconds. It can be longer or shorter than the pictures.
  public let length: Double

  /// `rate` is how many samples there are in a second.
  ///
  /// `Double`. As most cameras do it, if nothing else is chosen.
  public var rate = 48_000.0

  /// `channelCount` is for how many loudspeakers it is.
  ///
  /// `Int`. Two if nothing else is chosen. All of them get the same.
  public var channelCount = 2

  /// `isEnabled` tells if it shall be heard.
  ///
  /// `Bool`. A phone can store the same sound in two ways, and switches off one of them.
  public var isEnabled = true

  /// `init(pitch:length:)` creates a tone.
  ///
  /// - Parameters:
  ///   - pitch: `Double`. In hertz.
  ///   - length: `Double`. In seconds.
  public init(pitch: Double, length: Double) {
    self.pitch = pitch
    self.length = length
  }

  /// `format` tells how the samples are stored.
  ///
  /// `AudioStreamBasicDescription`. As whole numbers with 16 bits, without compression.
  private var format: AudioStreamBasicDescription {
    let size = UInt32(2 * channelCount)
    return AudioStreamBasicDescription(
      mSampleRate: rate, mFormatID: kAudioFormatLinearPCM,
      mFormatFlags: kAudioFormatFlagIsSignedInteger | kAudioFormatFlagIsPacked,
      mBytesPerPacket: size, mFramesPerPacket: 1, mBytesPerFrame: size,
      mChannelsPerFrame: UInt32(channelCount), mBitsPerChannel: 16, mReserved: 0)
  }

  /// `description()` tells macOS how the samples are stored.
  ///
  /// - Returns: `CMFormatDescription`. For the file.
  /// - Throws: `any Error`. If macOS does not accept it.
  func description() throws -> CMFormatDescription {
    try CMFormatDescription(audioStreamBasicDescription: format)
  }

  /// `samples()` makes the whole tone.
  ///
  /// - Returns: `CMReadySampleBuffer<CMSampleBuffer.DynamicContent>`. It starts at zero.
  /// - Throws: `any Error`. If macOS does not accept the format.
  func samples() throws -> CMReadySampleBuffer<CMSampleBuffer.DynamicContent> {
    let count = Int(length * rate)
    var bytes = Data(capacity: count * 2 * channelCount)
    for number in 0..<count {
      let sample = Int16(16_000 * sin(2 * .pi * pitch * Double(number) / rate))
      for _ in 0..<channelCount {
        bytes.append(contentsOf: [
          UInt8(truncatingIfNeeded: sample), UInt8(bitPattern: Int8(sample >> 8)),
        ])
      }
    }
    return CMReadySampleBuffer(
      CMReadySampleBuffer(
        audioDataBuffer: CMReadOnlyDataBlockBuffer(bytes), formatDescription: try description(),
        sampleCount: count, presentationTimeStamp: .zero))
  }
}
