// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import CoreGraphics
import Foundation
import OverlayRendering
import Testing
import simd

/// `ExactPicture` is a drawing by Core Graphics, with very exact edges.
///
/// ## Purpose
///
/// Core Graphics shares no code with the drawing engine, so both can only agree if both are right.
/// It draws everything several times as large, with smooth edges, and the pixels are then combined.
struct ExactPicture {
  /// `pixels` holds light and opacity.
  ///
  /// `[SIMD4<Float>]`. In the colors of sRGB, multiplied by the opacity, row by row from the top
  /// left.
  let pixels: [SIMD4<Float>]

  /// `init(width:height:detail:draw:)` creates a picture.
  ///
  /// - Parameters:
  ///   - width: `Int`. In pixels.
  ///   - height: `Int`. In pixels.
  ///   - detail: `Int`. How much larger Core Graphics draws. More than 4 changes nothing for
  ///     shapes. Text needs 8, because Core Text moves letters by a small part of its pixels.
  ///   - draw: `(CGContext) -> Void`. Draws with places to the right and down, in pixels. Shapes
  ///     and letters are white unless it says otherwise.
  /// - Throws: `any Error`. If there is not enough memory.
  init(width: Int, height: Int, detail: Int = 4, draw: (CGContext) -> Void) throws {
    let row = width * detail
    let light = try #require(CGColorSpace(name: CGColorSpace.extendedLinearSRGB))
    let format = CGBitmapInfo(
      alpha: .premultipliedLast, component: .float, byteOrder: .order16Little)
    let context = try #require(
      unsafe CGContext(
        data: nil, width: row, height: height * detail, bitsPerComponent: 16,
        bytesPerRow: row * MemoryLayout<SIMD4<Float16>>.stride, space: light, bitmapInfo: format))
    context.translateBy(x: 0, y: CGFloat(height * detail))
    context.scaleBy(x: CGFloat(detail), y: -CGFloat(detail))
    context.setFillColor(red: 1, green: 1, blue: 1, alpha: 1)
    draw(context)
    let bytes = try #require(context.makeImage()?.dataProvider?.data as Data?)
    let drawn = unsafe bytes.withUnsafeBytes {
      unsafe Array($0.bindMemory(to: SIMD4<Float16>.self))
    }
    var sums = [SIMD4<Float>](repeating: .zero, count: width * height)
    for (place, pixel) in drawn.enumerated() {
      sums[place / row / detail * width + place % row / detail] += SIMD4<Float>(pixel)
    }
    pixels = sums.map { $0 / Float(detail * detail) }
  }

  /// `differences(from:)` compares this picture with the same one by the drawing engine.
  ///
  /// - Parameter picture: `DrawnPicture`. A picture of the same size that holds light.
  /// - Returns: `(largest: Double, average: Double)`. How different the red, green, blue or opacity
  ///   of a pixel is. Pixels that are equal are left out of the average.
  func differences(from picture: DrawnPicture) -> (largest: Double, average: Double) {
    let differences = zip(picture.pixels, pixels).map { found, expected in
      Double(abs(SIMD4<Float>(found) - expected).max())
    }
    let changed = differences.filter { $0 > 0 }
    return (differences.max() ?? 0, changed.reduce(0, +) / Double(max(changed.count, 1)))
  }
}
