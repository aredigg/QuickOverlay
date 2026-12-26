// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import CoreVideo
import Metal

/// `VideoStorage` tells how a decoder stores the pictures of a video.
///
/// ## Purpose
///
/// A picture has two parts: the brightness of every point, and the tints, which are shared by four
/// points. The graphics processor reads both directly from the memory of the decoder, so nothing is
/// copied or converted before.
struct VideoStorage {
  /// `isDeep` tells if there are 10 bits for each number instead of 8.
  ///
  /// `Bool`. They are stored in the upper part of 16 bits.
  private let isDeep: Bool

  /// `isFull` tells if black is 0.
  ///
  /// `Bool`. Many cameras begin with 16 for black, and leave out the largest numbers as well.
  private let isFull: Bool

  /// `init(_:)` recognizes a format.
  ///
  /// The result is `nil` if the format is not known.
  ///
  /// - Parameter format: `CVPixelFormatType`. The number that Core Video has for it.
  init?(_ format: CVPixelFormatType) {
    switch format.rawValue {
    case kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange,
      kCVPixelFormatType_Lossless_420YpCbCr8BiPlanarVideoRange:
      (isDeep, isFull) = (false, false)
    case kCVPixelFormatType_420YpCbCr8BiPlanarFullRange,
      kCVPixelFormatType_Lossless_420YpCbCr8BiPlanarFullRange:
      (isDeep, isFull) = (false, true)
    case kCVPixelFormatType_420YpCbCr10BiPlanarVideoRange:
      (isDeep, isFull) = (true, false)
    case kCVPixelFormatType_420YpCbCr10BiPlanarFullRange:
      (isDeep, isFull) = (true, true)
    default: return nil
    }
  }

  /// `formats` tells Metal how both parts are stored.
  ///
  /// `[MTLPixelFormat]`. The brightness, and then the tints.
  var formats: [MTLPixelFormat] { isDeep ? [.r16Unorm, .rg16Unorm] : [.r8Unorm, .rg8Unorm] }

  /// `brightness` turns what Metal reads into a brightness.
  ///
  /// `(factor: Double, addend: Double)`. The result is 0 for black and 1 for white.
  var brightness: (factor: Double, addend: Double) {
    let (black, white) = isFull ? (0, largest) : (16 * step, 235 * step)
    return (highest / (white - black), -black / (white - black))
  }

  /// `tint` turns what Metal reads into a difference from gray.
  ///
  /// `(factor: Double, addend: Double)`. The result is from -0.5 to 0.5.
  var tint: (factor: Double, addend: Double) {
    let range = isFull ? largest : 224 * step
    return (highest / range, -128 * step / range)
  }

  /// `step` is how much finer the numbers are than those with 8 bits.
  ///
  /// `Double`. The standards state everything for 8 bits, and multiply it with this.
  private var step: Double { isDeep ? 4 : 1 }

  /// `largest` is the largest number that can be stored.
  ///
  /// `Double`. All bits are 1.
  private var largest: Double { 256 * step - 1 }

  /// `highest` is the number that Metal calls 1.
  ///
  /// `Double`. A little more than ``largest`` for 10 bits, because Metal always reads 16.
  private var highest: Double { isDeep ? 65535.0 / 64 : 255 }
}
