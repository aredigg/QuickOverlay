// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import CoreGraphics
import Foundation
import Testing

/// `ExactPicture` is a white drawing by Core Graphics, with very exact edges.
///
/// ## Purpose
///
/// Core Graphics shares no code with the drawing engine, so both can only agree if both are right.
/// It draws everything four times as large, with smooth edges, and the pixels are then combined.
struct ExactPicture {
  /// `detail` is how much larger Core Graphics draws.
  ///
  /// `Int`. More would no longer change the result.
  private static let detail = 4

  /// `coverage` tells how much of each pixel is covered.
  ///
  /// `[Double]`. From 0 to 1, row by row from the top left.
  let coverage: [Double]

  /// `init(width:height:draw:)` creates a picture.
  ///
  /// - Parameters:
  ///   - width: `Int`. In pixels.
  ///   - height: `Int`. In pixels.
  ///   - draw: `(CGContext) -> Void`. Draws with places to the right and down, in pixels.
  /// - Throws: `any Error`. If there is not enough memory.
  init(width: Int, height: Int, draw: (CGContext) -> Void) throws {
    let detail = Self.detail
    let row = width * detail
    let context = try #require(
      unsafe CGContext(
        data: nil, width: row, height: height * detail, bitsPerComponent: 8, bytesPerRow: row,
        space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue))
    context.translateBy(x: 0, y: CGFloat(height * detail))
    context.scaleBy(x: CGFloat(detail), y: -CGFloat(detail))
    context.setFillColor(gray: 1, alpha: 1)
    draw(context)
    let bytes = try #require(context.makeImage()?.dataProvider?.data as Data?)
    var sums = [Int](repeating: 0, count: width * height)
    for (place, byte) in bytes.enumerated() {
      sums[place / row / detail * width + place % row / detail] += Int(byte)
    }
    coverage = sums.map { Double($0) / Double(255 * detail * detail) }
  }
}
