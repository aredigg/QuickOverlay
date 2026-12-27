// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Metal

/// `DrawnPicture` is a finished picture in the memory of the app.
///
/// ## Purpose
///
/// For single pictures that the app itself looks at or saves. Playback and export do not use it,
/// because copying every picture would cost time.
public struct DrawnPicture: Sendable, Equatable {
  /// `size` is how large the picture is.
  ///
  /// `PictureSize`. In pixels.
  public let size: PictureSize

  /// `encoding` tells what the numbers mean.
  ///
  /// `PictureEncoding`. As it was asked for.
  public let encoding: PictureEncoding

  /// `pixels` holds the colors.
  ///
  /// `[SIMD4<Float16>]`. Red, green, blue and opacity, row by row from the top left.
  public let pixels: [SIMD4<Float16>]

  /// `init(of:size:encoding:)` copies a picture from the graphics processor.
  ///
  /// - Parameters:
  ///   - texture: `any MTLTexture`. The picture. The graphics processor must be done with it.
  ///   - size: `PictureSize`. How large it is.
  ///   - encoding: `PictureEncoding`. What its numbers mean.
  init(of texture: any MTLTexture, size: PictureSize, encoding: PictureEncoding) {
    self.size = size
    self.encoding = encoding
    let row = size.width * MemoryLayout<SIMD4<Float16>>.stride
    let count = size.width * size.height
    pixels = unsafe [SIMD4<Float16>](unsafeUninitializedCapacity: count) { memory, filled in
      guard let start = memory.baseAddress else { return }
      unsafe texture.getBytes(
        start, bytesPerRow: row, from: MTLRegionMake2D(0, 0, size.width, size.height),
        mipmapLevel: 0)
      filled = count
    }
  }

  /// `pixel(x:y:)` returns one pixel.
  ///
  /// - Parameters:
  ///   - x: `Int`. The column, from 0 at the left. It must be inside of the picture.
  ///   - y: `Int`. The row, from 0 at the top. It must be inside of the picture.
  /// - Returns: `SIMD4<Float16>`. Red, green, blue and opacity.
  public func pixel(x: Int, y: Int) -> SIMD4<Float16> {
    pixels[y * size.width + x]
  }
}
