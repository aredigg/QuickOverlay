// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import CoreGraphics
import Foundation
import OverlayRendering
import Testing

/// `ExactPicture` is a white drawing by Core Graphics, with very exact edges.
///
/// ## Purpose
///
/// Core Graphics shares no code with the drawing engine, so both can only agree if both are right.
/// It draws everything several times as large, with smooth edges, and the pixels are then combined.
struct ExactPicture {
  /// `coverage` tells how much of each pixel is covered.
  ///
  /// `[Double]`. From 0 to 1, row by row from the top left.
  let coverage: [Double]

  /// `init(width:height:detail:draw:)` creates a picture.
  ///
  /// - Parameters:
  ///   - width: `Int`. In pixels.
  ///   - height: `Int`. In pixels.
  ///   - detail: `Int`. How much larger Core Graphics draws. More than 4 changes nothing for
  ///     shapes. Text needs 8, because Core Text moves letters by a small part of its pixels.
  ///   - draw: `(CGContext) -> Void`. Draws with places to the right and down, in pixels.
  /// - Throws: `any Error`. If there is not enough memory.
  init(width: Int, height: Int, detail: Int = 4, draw: (CGContext) -> Void) throws {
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

  /// `differences(from:)` compares this picture with the same one by the drawing engine.
  ///
  /// - Parameter picture: `DrawnPicture`. A picture of the same size.
  /// - Returns: `(largest: Double, average: Double)`. How different single pixels are. Those that
  ///   are equal are left out of the average.
  func differences(from picture: DrawnPicture) -> (largest: Double, average: Double) {
    let differences = zip(picture.pixels, coverage).map { abs(Double($0.w) - $1) }
    let changed = differences.filter { $0 > 0 }
    return (differences.max() ?? 0, changed.reduce(0, +) / Double(max(changed.count, 1)))
  }
}
