// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import CoreGraphics
import Metal
import OverlayFoundation

/// `ImageStore` keeps images in memory that the graphics processor can read.
///
/// ## Purpose
///
/// Images come with many kinds of numbers and colors, and the drawing engine only knows light. The
/// same images are drawn in every frame, and turning one into light takes far longer than drawing
/// it, so it is only done when the image is new.
struct ImageStore {
  /// `device` is where the memory belongs to.
  ///
  /// `any MTLDevice`. The graphics processor that draws.
  private let device: any MTLDevice

  /// `prepared` holds the images that were used last.
  ///
  /// `RecentValues<CGImage, any MTLTexture>`. Up to twice 256 MB. An emoji needs 0.3 MB, and an
  /// image that fills a picture in 4K needs 90 MB. Images are equal only if they are the same
  /// object.
  private var prepared = RecentValues<CGImage, any MTLTexture>(limit: 256 << 20) {
    $0.allocatedSize
  }

  /// `init(on:)` creates an empty store.
  ///
  /// - Parameter device: `any MTLDevice`. The graphics processor that draws.
  init(on device: any MTLDevice) {
    self.device = device
  }

  /// `texture(of:)` finds the memory with an image, or prepares it.
  ///
  /// - Parameter used: `UsedImage`. The image and its levels.
  /// - Returns: `any MTLTexture`. The image as light, in all levels. Whoever draws with it must
  ///   hold on to it, because the store can drop it when it needs room.
  /// - Throws: `RenderingError`. If there is not enough memory.
  mutating func texture(of used: UsedImage) throws(RenderingError) -> any MTLTexture {
    let device = device
    return try prepared.value(for: used.image) { () throws(RenderingError) in
      let first = used.levels.size(of: 0)
      let descriptor = MTLTextureDescriptor.texture2DDescriptor(
        pixelFormat: FrameSlot.pixelFormat, width: first.width, height: first.height,
        mipmapped: true)
      descriptor.mipmapLevelCount = used.levels.count
      descriptor.storageMode = .shared
      descriptor.usage = .shaderRead
      guard let texture = device.makeTexture(descriptor: descriptor) else { throw .outOfMemory }
      var image = used.image
      for level in 0..<used.levels.count {
        image = try Self.copy(image, to: level, in: used.levels, of: texture)
      }
      return texture
    }
  }

  /// `copy(_:to:in:of:)` turns an image into light, and fits it into one level.
  ///
  /// If the level is smaller, each of its points becomes the average of exactly the area that it
  /// covers. Core Graphics calls this a medium quality. Its high quality looks sharper, but makes
  /// edges lighter than white and darker than black. The image replaces what was there before,
  /// which is much faster than putting it on top.
  ///
  /// - Parameters:
  ///   - image: `CGImage`. The image.
  ///   - level: `Int`. The number of the level.
  ///   - levels: `ImageLevels`. How large each level is.
  ///   - texture: `any MTLTexture`. Gets the points.
  /// - Returns: `CGImage`. The same points, for the next level.
  /// - Throws: `RenderingError`. If there is not enough memory.
  private static func copy(
    _ image: CGImage, to level: Int, in levels: ImageLevels, of texture: any MTLTexture
  ) throws(RenderingError) -> CGImage {
    let (width, height) = levels.size(of: level)
    let format = CGBitmapInfo(
      alpha: .premultipliedLast, component: .float, byteOrder: .order16Little)
    guard let light = CGColorSpace(name: CGColorSpace.extendedLinearSRGB),
      let context = unsafe CGContext(
        data: nil, width: width, height: height, bitsPerComponent: 16, bytesPerRow: 0,
        space: light, bitmapInfo: format)
    else { throw .outOfMemory }
    context.interpolationQuality = .medium
    context.setBlendMode(.copy)
    context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
    guard let points = unsafe context.data, let copy = context.makeImage() else {
      throw .outOfMemory
    }
    unsafe texture.replace(
      region: MTLRegionMake2D(0, 0, width, height), mipmapLevel: level, withBytes: points,
      bytesPerRow: context.bytesPerRow)
    return copy
  }
}
