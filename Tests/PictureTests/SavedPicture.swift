// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import CoreGraphics
import Foundation
import ImageIO
import OverlayRendering
import Testing
import simd

/// `SavedPicture` is a picture with the whole numbers that a file holds.
///
/// ## Purpose
///
/// Approved pictures are PNG files, because everybody can open them, and GitHub shows the old one
/// beside the new one. They are opaque and have the colors of sRGB.
struct SavedPicture {
  /// `tolerance` is how much a color may differ from the approved one.
  ///
  /// `Double`. As a part of the whole range. Another graphics processor may round differently,
  /// which changes a number by 1 of 255. Nobody can see less than twice as much.
  private static let tolerance = 0.01

  /// `width` is the number of pixels from left to right.
  ///
  /// `Int`. More than 0.
  private let width: Int

  /// `pixels` holds the colors.
  ///
  /// `[SIMD4<UInt8>]`. Red, green, blue and a number that means nothing, row by row from the top
  /// left.
  private let pixels: [SIMD4<UInt8>]

  /// `init(width:pixels:)` creates a picture from its pixels.
  ///
  /// - Parameters:
  ///   - width: `Int`. The number of pixels from left to right.
  ///   - pixels: `[SIMD4<UInt8>]`. The colors, row by row from the top left.
  private init(width: Int, pixels: [SIMD4<UInt8>]) {
    self.width = width
    self.pixels = pixels
  }

  /// `init(_:)` rounds what the drawing engine has made.
  ///
  /// - Parameter picture: `DrawnPicture`. An opaque picture with the numbers of sRGB.
  init(_ picture: DrawnPicture) {
    width = picture.size.width
    pixels = picture.pixels.map { pixel in
      SIMD4<UInt8>(SIMD4<Float>(pixel) * 255, rounding: .toNearestOrAwayFromZero)
    }
  }

  /// `init(named:)` opens an approved picture.
  ///
  /// The result is `nil` if there is none.
  ///
  /// - Parameter name: `String`. The name of the file, without its ending.
  /// - Throws: `any Error`. If the file is no picture.
  init?(named name: String) throws {
    let file = Bundle.module.url(
      forResource: name, withExtension: "png", subdirectory: "References")
    guard let file else { return nil }
    let source = try #require(CGImageSourceCreateWithURL(file as CFURL, nil))
    let image = try #require(CGImageSourceCreateImageAtIndex(source, 0, nil))
    let context = try #require(
      unsafe CGContext(
        data: nil, width: image.width, height: image.height, bitsPerComponent: 8,
        bytesPerRow: 4 * image.width, space: try Self.space, bitmapInfo: Self.format))
    context.setBlendMode(.copy)
    context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
    let bytes = try #require(context.makeImage()?.dataProvider?.data as Data?)
    width = image.width
    pixels = unsafe bytes.withUnsafeBytes { unsafe Array($0.bindMemory(to: SIMD4<UInt8>.self)) }
  }

  /// `space` tells what the numbers mean.
  ///
  /// `CGColorSpace`. The one that nearly all pictures in the internet have.
  ///
  /// - Throws: `any Error`. If the system does not know it.
  private static var space: CGColorSpace {
    get throws { try #require(CGColorSpace(name: CGColorSpace.sRGB)) }
  }

  /// `format` tells how a pixel lies in memory.
  ///
  /// `CGBitmapInfo`. Red comes first, and the fourth number is skipped.
  private static let format = CGBitmapInfo(alpha: .noneSkipLast, component: .integer)

  /// `image` is the picture for Apple's frameworks.
  ///
  /// `CGImage`. Can be saved as a file.
  ///
  /// - Throws: `any Error`. If there is not enough memory.
  var image: CGImage {
    get throws {
      let data = pixels.withUnsafeBytes { unsafe Data($0) }
      let provider = try #require(CGDataProvider(data: data as CFData))
      return try #require(
        unsafe CGImage(
          width: width, height: pixels.count / width, bitsPerComponent: 8, bitsPerPixel: 32,
          bytesPerRow: 4 * width, space: try Self.space, bitmapInfo: Self.format,
          provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent))
    }
  }

  /// `changes(since:)` finds everything that does not look the same any more.
  ///
  /// - Parameter approved: `SavedPicture`. How it should look.
  /// - Returns: `(count: Int, largest: Double, picture: SavedPicture)`. The number of pixels that
  ///   have changed by more than ``tolerance``, the largest change as a part of the whole range,
  ///   and the approved picture, dark, with everything that has changed in a bright color.
  func changes(
    since approved: SavedPicture
  ) -> (count: Int, largest: Double, picture: SavedPicture) {
    guard width == approved.width, pixels.count == approved.pixels.count else {
      return (pixels.count, 1, self)
    }
    var (count, largest) = (0, 0.0)
    let marked = zip(pixels, approved.pixels).map { new, old in
      let away = abs(SIMD4<Float>(new) - SIMD4<Float>(old)) / 255
      let change = Double(max(away.x, away.y, away.z))
      largest = max(largest, change)
      guard change > Self.tolerance else { return old / 4 }
      count += 1
      return SIMD4(255, 0, 255, 255)
    }
    return (count, largest, SavedPicture(width: width, pixels: marked))
  }
}
