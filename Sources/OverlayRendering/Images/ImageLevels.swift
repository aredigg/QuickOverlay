// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import CoreGraphics
import simd

/// `ImageLevels` tells in which sizes an image is kept.
///
/// ## Purpose
///
/// An image is often shown much smaller than it is. Each pixel must then show the average of many
/// points of the image, or thin lines in it would flicker. The graphics processor calculates this
/// average exactly. If it had to read too many points, it reads a smaller copy of the image
/// instead. Each level is a copy with half the width and half the height of the one before.
struct ImageLevels {
  /// `longest` is how many points the longer side of the first level can have.
  ///
  /// `Double`. Enough to fill a picture in 4K. Larger images are made smaller.
  private static let longest = 4_096.0

  /// `shortest` is how many points the longer side of the last level can have.
  ///
  /// `Int`. An image that would need an even smaller copy is shown with a few pixels only, so it
  /// takes no time.
  private static let shortest = 64

  /// `large` is how many points a level can have before a smaller one is preferred.
  ///
  /// `Int`. About a million. The graphics processor reads them in 0.2 ms.
  private static let large = 1 << 20

  /// `width` is the width of the first level.
  ///
  /// `Int`. In points.
  let width: Int

  /// `height` is the height of the first level.
  ///
  /// `Int`. In points.
  let height: Int

  /// `count` is the number of levels.
  ///
  /// `Int`. From 1 to 7.
  let count: Int

  /// `init(of:)` finds the right levels for an image.
  ///
  /// - Parameter image: `CGImage`. The image.
  init(of image: CGImage) {
    let size = SIMD2(Double(image.width), Double(image.height))
    let first = (size * min(Self.longest / size.max(), 1)).rounded(.up)
    (width, height) = (Int(first.x), Int(first.y))
    var count = 1
    while max(width, height) >> (count - 1) > Self.shortest { count += 1 }
    self.count = count
  }

  /// `size(of:)` tells how large a level is.
  ///
  /// - Parameter level: `Int`. From 0 to ``count`` - 1.
  /// - Returns: `(width: Int, height: Int)`. In points of this level. Metal expects the same.
  func size(of level: Int) -> (width: Int, height: Int) {
    (max(width >> level, 1), max(height >> level, 1))
  }

  /// `numbers(for:)` tells the graphics processor what to read.
  ///
  /// The next level is taken when a pixel covers 16 points next to each other. It then sees 8
  /// larger ones instead, and nobody can see the difference. If the image has very many points,
  /// this already happens at 4 points.
  ///
  /// - Parameter size: `SIMD2<Double>`. How large the image is shown, in pixels.
  /// - Returns: `SIMD4<Double>`. How many points of the level are next to each other and below each
  ///   other, and the number of the level.
  func numbers(for size: SIMD2<Double>) -> SIMD4<Double> {
    var covered = (SIMD2(Double(width), Double(height)) / size).min()
    var (level, points) = (0, self.size(of: 0))
    while level < count - 1, covered >= (points.width * points.height > Self.large ? 4 : 16) {
      (level, covered) = (level + 1, covered / 2)
      points = self.size(of: level)
    }
    return SIMD4(Double(points.width), Double(points.height), Double(level), 0)
  }
}
