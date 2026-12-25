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
  public let width: Int

  /// `height` is the number of pixels from top to bottom.
  ///
  /// `Int`. From 1 to ``largestSide``.
  public let height: Int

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

  /// `scale` is how many pixels one unit of a display list has.
  ///
  /// `Double`. The shorter side has 1080 units, so an overlay takes up the same part of the picture
  /// in every size, also when the video is upright.
  var scale: Double { Double(min(width, height)) / 1080 }
}
