// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

/// `PictureSize` is how many pixels a picture has.
///
/// ## Purpose
///
/// Sizes that no picture can have are refused here, so the drawing engine does not have to expect
/// them.
public struct PictureSize: Sendable, Hashable {
  /// `largestSide` is the longest side that is allowed.
  ///
  /// `Int`. In pixels. Every graphics processor with Metal 4 can draw this much, which is four
  /// times as wide as 3840×2160.
  public static let largestSide = 16_384

  /// `width` is the number of pixels from left to right.
  ///
  /// `Int`. From 1 to ``largestSide``.
  public private(set) var width: Int

  /// `height` is the number of pixels from top to bottom.
  ///
  /// `Int`. From 1 to ``largestSide``.
  public private(set) var height: Int

  /// `init(width:height:)` creates a size.
  ///
  /// The result is `nil` if a side is shorter than 1 or longer than ``largestSide``.
  ///
  /// - Parameters:
  ///   - width: `Int`. In pixels.
  ///   - height: `Int`. In pixels.
  public init?(width: Int, height: Int) {
    let sides = 1...Self.largestSide
    guard sides.contains(width), sides.contains(height) else { return nil }
    self.width = width
    self.height = height
  }

  /// `fitted(into:)` makes a picture as large as possible, without changing its shape.
  ///
  /// - Parameter space: `PictureSize`. The place that there is for it.
  /// - Returns: `PictureSize`. As wide or as high as the place. The other side is rounded to whole
  ///   pixels.
  public func fitted(into space: PictureSize) -> PictureSize {
    var size = space
    if width * space.height > space.width * height {
      size.height = max(1, (space.width * height + width / 2) / width)
    } else {
      size.width = max(1, (space.height * width + height / 2) / height)
    }
    return size
  }

  /// `scale` is how many pixels one unit of a display list has.
  ///
  /// `Double`. The shorter side has 1080 units, so an overlay takes up the same part of the picture
  /// in every size, also when the video is upright.
  var scale: Double { Double(min(width, height)) / 1080 }

  /// `space` is how much room an overlay has on the picture.
  ///
  /// `SIMD2<Double>`. The width and height in units of a display list. The shorter one is 1080.
  public var space: SIMD2<Double> { SIMD2(Double(width), Double(height)) / scale }
}
