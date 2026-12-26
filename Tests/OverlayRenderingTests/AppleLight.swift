// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import CoreGraphics
import CoreImage
import CoreVideo
import Testing

/// `AppleLight` is what Core Image makes of a picture of a video.
///
/// ## Purpose
///
/// Core Image reads the numbers of a video in the same way as Apple's player, and shares no code
/// with the drawing engine. Both can only agree if both are right.
struct AppleLight {
  /// `width` is how many pixels are next to each other.
  ///
  /// `Int`. The same as in the video.
  private let width: Int

  /// `pixels` holds the light.
  ///
  /// `[SIMD4<Float>]`. In the colors of sRGB, row by row from the top left. Can be below 0 and
  /// above 1.
  private let pixels: [SIMD4<Float>]

  /// `init(of:)` converts a picture.
  ///
  /// - Parameter picture: `CVReadOnlyPixelBuffer`. The picture of a video.
  /// - Throws: `any Error`. If Core Image cannot do it.
  init(of picture: CVReadOnlyPixelBuffer) throws {
    let light = try #require(CGColorSpace(name: CGColorSpace.extendedLinearSRGB))
    let context = CIContext(options: [
      .workingColorSpace: light, .workingFormat: CIFormat.RGBAf, .cacheIntermediates: false,
    ])
    let (width, height) = (picture.size.width, picture.size.height)
    let image = picture.withUnsafeBuffer { CIImage(cvPixelBuffer: $0) }
    var pixels = [SIMD4<Float>](repeating: .zero, count: width * height)
    pixels.withUnsafeMutableBytes { bytes in
      guard let start = bytes.baseAddress else { return }
      unsafe context.render(
        image, toBitmap: start, rowBytes: width * MemoryLayout<SIMD4<Float>>.stride,
        bounds: CGRect(x: 0, y: 0, width: width, height: height), format: .RGBAf, colorSpace: light)
    }
    self.width = width
    self.pixels = pixels
  }

  /// `pixel(x:y:)` returns one pixel.
  ///
  /// - Parameters:
  ///   - x: `Int`. The column, from 0 at the left.
  ///   - y: `Int`. The row, from 0 at the top.
  /// - Returns: `SIMD4<Float>`. Red, green and blue light, and the opacity.
  func pixel(x: Int, y: Int) -> SIMD4<Float> {
    pixels[y * width + x]
  }
}
