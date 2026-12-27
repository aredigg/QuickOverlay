// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

public import CoreVideo
import IOSurface
import Metal
public import MovieContainer

/// `VideoPicture` is one picture of a video, ready to be drawn.
///
/// ## Purpose
///
/// Holds on to the memory of the decoder for as long as the picture is needed. What cannot be drawn
/// is refused here, so the drawing engine does not have to expect it.
public struct VideoPicture: Sendable {
  /// `formats` are the ways of storing pictures that a decoder should choose from.
  ///
  /// `[CVPixelFormatType]`. Together, they have a place for every number of a video, so nothing is
  /// lost. Those with 8 bits are packed. A decoder makes them faster, and they are smaller. The
  /// graphics processor cannot read packed ones with 10 bits.
  public static let formats = [
    kCVPixelFormatType_Lossless_420YpCbCr8BiPlanarFullRange,
    kCVPixelFormatType_Lossless_420YpCbCr8BiPlanarVideoRange,
    kCVPixelFormatType_420YpCbCr10BiPlanarVideoRange,
    kCVPixelFormatType_420YpCbCr10BiPlanarFullRange,
  ].map(CVPixelFormatType.init(rawValue:))

  /// `buffer` is the memory of the decoder.
  ///
  /// `CVReadOnlyPixelBuffer`. The decoder uses it again as soon as nobody holds it.
  private let buffer: CVReadOnlyPixelBuffer

  /// `surface` is the number that macOS has given to this memory.
  ///
  /// `UInt32`. The decoder writes later pictures into the same memory, and they have the same
  /// number then.
  let surface: UInt32

  /// `storage` tells how the numbers are stored.
  ///
  /// `VideoStorage`. One of those that the graphics processor can read directly.
  let storage: VideoStorage

  /// `colors` tells what the numbers mean.
  ///
  /// `VideoColors`. As the video states it.
  let colors: VideoColors

  /// `framing` tells which part of the picture is shown, and which way up.
  ///
  /// `PictureFraming`. A decoder does not know that.
  let framing: PictureFraming

  /// `init(_:framing:)` takes over a picture from a decoder.
  ///
  /// - Parameters:
  ///   - buffer: `CVReadOnlyPixelBuffer`. The picture, as it is stored in the file.
  ///   - framing: `PictureFraming`. How the file wants it to be shown.
  /// - Throws: `RenderingError`. If its numbers are not known, or if the graphics processor cannot
  ///   reach them.
  public init(
    _ buffer: CVReadOnlyPixelBuffer, framing: PictureFraming
  ) throws(RenderingError) {
    let surface = buffer.withUnsafeBackingIOSurfaceIfPresent { $0.surfaceID }
    guard let surface, let storage = VideoStorage(buffer.pixelFormatType),
      let colors = VideoColors(of: buffer)
    else { throw .unknownVideo }
    self.buffer = buffer
    self.surface = surface
    self.storage = storage
    self.colors = colors
    self.framing = framing
  }

  /// `sizes` tells how many numbers each part of the picture has.
  ///
  /// `[SIMD2<Double>]`. Next to each other and below each other, for the brightness and then for
  /// the tints.
  var sizes: [SIMD2<Double>] {
    buffer.planeProperties.map { SIMD2(Double($0.size.width), Double($0.size.height)) }
  }

  /// `textures(on:)` lets the graphics processor read the memory of the decoder.
  ///
  /// ``SurfaceStore`` calls this only once for each memory, because it takes long.
  ///
  /// - Parameter device: `any MTLDevice`. The graphics processor.
  /// - Returns: `[any MTLTexture]`. The brightness, and then the tints. They only show this picture
  ///   as long as somebody holds it. Later, they show what the decoder has written then.
  /// - Throws: `RenderingError`. If there is not enough memory.
  func textures(on device: any MTLDevice) throws(RenderingError) -> [any MTLTexture] {
    let textures = buffer.withUnsafeBackingIOSurfaceIfPresent { surface in
      zip(sizes, storage.formats).enumerated().compactMap { number, part in
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(
          pixelFormat: part.1, width: Int(part.0.x), height: Int(part.0.y), mipmapped: false)
        descriptor.usage = .shaderRead
        return device.makeTexture(descriptor: descriptor, iosurface: surface, plane: number)
      }
    }
    guard let textures, textures.count == storage.formats.count else { throw .outOfMemory }
    return textures
  }
}
