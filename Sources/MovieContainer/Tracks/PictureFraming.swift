// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import CoreGraphics
import OverlayFoundation

/// `PictureFraming` tells which part of a stored picture is shown, and which way up.
///
/// ## Purpose
///
/// Cameras store pictures in the way that is easiest for them. An upright video often lies on its
/// side in the file, and some pictures have edges that nobody shall see. Whoever draws a picture of
/// a video needs to know that.
///
/// All places are parts of the stored picture: 0 is its left or upper edge, and 1 is its right or
/// lower edge. So they are also right for a decoder that hands over smaller pictures.
public struct PictureFraming: Hashable, Sendable {
  /// `whole` shows a picture completely, and as it is stored.
  ///
  /// `PictureFraming`. This is right for most cameras.
  public static let whole = PictureFraming(start: .zero, right: [1, 0], down: [0, 1])

  /// `start` is what is in the upper left corner of the screen.
  ///
  /// `SIMD2<Double>`. A place in the stored picture.
  public let start: SIMD2<Double>

  /// `right` leads from there to what is in the upper right corner.
  ///
  /// `SIMD2<Double>`. One of the numbers is always 0, because pictures are only turned by quarters.
  public let right: SIMD2<Double>

  /// `down` leads from the upper left corner to what is in the lower left corner.
  ///
  /// `SIMD2<Double>`. One of the numbers is always 0.
  public let down: SIMD2<Double>

  /// `init(start:right:down:)` describes a framing that is already known.
  ///
  /// - Parameters:
  ///   - start: `SIMD2<Double>`. What is in the upper left corner of the screen.
  ///   - right: `SIMD2<Double>`. The way from there to the upper right corner.
  ///   - down: `SIMD2<Double>`. The way from there to the lower left corner.
  public init(start: SIMD2<Double>, right: SIMD2<Double>, down: SIMD2<Double>) {
    self.start = start
    self.right = right
    self.down = down
  }

  /// `init(of:header:)` turns a part of the stored pictures as the header of their track says.
  ///
  /// A header can also stretch, slant or turn pictures by any angle. Apple's player only does
  /// quarter turns and mirrors, and ignores everything else. So does this.
  ///
  /// - Parameters:
  ///   - part: `CGRect`. The part of the stored picture that shall be seen.
  ///   - header: `ByteView`. The content of the box `tkhd`.
  init(of part: CGRect, header: ByteView) {
    let isLong = (try? header.number(at: 0, as: UInt8.self)) == 1
    let matrix =
      (try? header.numbers(at: isLong ? 52 : 40, count: 9, as: Int32.self))
      ?? .init(repeating: 0, count: 9)
    let turn = [0, 1, 3, 4].map { Double(matrix[$0].signum()) }
    let isTurn =
      [matrix[2], matrix[5], matrix[8]] == [0, 0, 1 << 30]
      && [[1, 0, 0, 1], [0, 1, 1, 0]].contains(turn.map(abs))
    let right: SIMD2<Double> = isTurn ? [turn[0], turn[2]] : [1, 0]
    let down: SIMD2<Double> = isTurn ? [turn[1], turn[3]] : [0, 1]
    let (corner, size) = (
      SIMD2<Double>(part.minX, part.minY), SIMD2<Double>(part.width, part.height)
    )
    start = corner + size.replacing(with: 0, where: right + down .> 0)
    self.right = right * size
    self.down = down * size
  }
}
