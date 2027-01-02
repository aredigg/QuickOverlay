// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

public import CoreGraphics
import Foundation

extension DrawnPicture {
  /// `image` is the picture in the form that macOS can show.
  ///
  /// `CGImage?`. With all its light, and as transparent as it was drawn. `nil` if the picture was
  /// not drawn with ``PictureEncoding/light``, or if the Mac has no memory left.
  public var image: CGImage? {
    guard encoding == .light, let space = CGColorSpace(name: CGColorSpace.extendedLinearSRGB)
    else { return nil }
    let data = pixels.withUnsafeBytes { unsafe Data($0) }
    guard let provider = CGDataProvider(data: data as CFData) else { return nil }
    let format = CGBitmapInfo(
      alpha: .premultipliedLast, component: .float, byteOrder: .order16Little)
    return unsafe CGImage(
      width: size.width, height: size.height, bitsPerComponent: 16, bitsPerPixel: 64,
      bytesPerRow: 8 * size.width, space: space, bitmapInfo: format, provider: provider,
      decode: nil, shouldInterpolate: true, intent: .defaultIntent)
  }
}
