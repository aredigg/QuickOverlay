// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import simd

/// `DrawnElement` is one element in the form that the graphics processor reads.
///
/// ## Purpose
///
/// The same structure is written in Metal's language in `Element.h`, with the same names in the
/// same order. A test compares both, because a difference would mix up all numbers.
struct DrawnElement: Equatable {
  /// `Kind` tells how the covered part of a pixel is calculated.
  ///
  /// ## Purpose
  ///
  /// `ElementKind` in `Element.h` has the same numbers.
  enum Kind: UInt32 {
    /// `everything` covers every pixel. It is used for layers that are not cut off.
    case everything = 0

    /// `box` is a rectangle whose corners can be round.
    ///
    /// Numbers: half of its width, half of its height, and the radius of its corners.
    case box = 1

    /// `flatRing` is a ring, or a part of one that is cut straight at both ends.
    ///
    /// Numbers: the inner radius, the outer radius, and the cosine and the sine of the angle
    /// between the direction to the right and either end.
    case flatRing = 2

    /// `roundRing` is a part of a ring with round ends.
    ///
    /// Numbers: the radius of the middle of the band, half of its thickness, and the same angle.
    case roundRing = 3

    /// `needle` is a line to the right that begins and ends round, with two different widths.
    ///
    /// Numbers: half of the width where it begins, half of the width where it ends, its length, and
    /// how much its sides lean.
    case needle = 4

    /// `outline` is any other shape. It is drawn by a program of its own.
    ///
    /// Numbers: how many cells are next to each other, how many are below each other, and how far a
    /// cell also sees what is around it.
    case outline = 5

    /// `image` is a rectangle with its own colors. It is drawn by a program of its own.
    ///
    /// Numbers: how many points of the image are next to each other, how many are below each other,
    /// and the number of the level they are in.
    case image = 6
  }

  /// `origin` is where the zero point of the element is.
  ///
  /// `SIMD2<Float>`. In pixels, from the top left of the picture.
  let origin: SIMD2<Float>

  /// `direction` is where the element's own direction to the right points.
  ///
  /// `SIMD2<Float>`. Its length is 1.
  let direction: SIMD2<Float>

  /// `area` is the smallest rectangle around the element.
  ///
  /// `SIMD4<Float>`. Left, top, right and bottom in pixels, counted from the zero point along the
  /// element's own directions.
  let area: SIMD4<Float>

  /// `color` is the light and the opacity.
  ///
  /// `SIMD4<Float>`. The light is already multiplied by the opacity.
  let color: SIMD4<Float>

  /// `numbers` describes the shape.
  ///
  /// `SIMD4<Float>`. Lengths are in pixels. The order is explained for each ``Kind``.
  let numbers: SIMD4<Float>

  /// `kind` says what the numbers mean.
  ///
  /// `UInt32`. The number of a ``Kind``.
  let kind: UInt32

  /// `cells` is where the cells of an outline are in memory.
  ///
  /// `UInt64`. An address for the graphics processor. 0 for simple shapes, and as long as the
  /// address is not known.
  var cells: UInt64 = 0

  /// `image` is where an image is in memory.
  ///
  /// `UInt64`. A name that Metal gives to the memory. 0 for other elements, and as long as the name
  /// is not known.
  var image: UInt64 = 0

  /// `region` is the part of the picture that the element can change.
  ///
  /// `PixelRegion`. Can be larger than the picture, and is empty if the place is not known. An
  /// element can touch a pixel whose middle is outside of it, so half a pixel is added on all
  /// sides, measured along the element's own directions.
  var region: PixelRegion {
    let (origin, direction) = (SIMD2<Double>(origin), SIMD2<Double>(direction))
    let (low, high) = (SIMD2<Double>(area.lowHalf), SIMD2<Double>(area.highHalf))
    let (center, half) = ((low + high) / 2, (high - low) / 2 + 0.5)
    let middle = origin + center.x * direction + center.y * [-direction.y, direction.x]
    let turned = abs(direction)
    let reach = half.x * turned + half.y * [turned.y, turned.x]
    return PixelRegion(from: middle - reach, to: middle + reach)
  }
}

/// This extension keeps the initializer that Swift writes for all members.
extension DrawnElement {
  /// `init(fading:)` creates an element that changes how much a whole layer covers.
  ///
  /// - Parameter opacity: `Double`. From 0 to 1.
  init(fading opacity: Double) {
    self.init(
      origin: .zero, direction: [1, 0], area: .zero, color: SIMD4(repeating: Float(opacity)),
      numbers: .zero, kind: Kind.everything.rawValue)
  }
}
