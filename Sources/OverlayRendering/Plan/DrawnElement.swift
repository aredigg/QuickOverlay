// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import OverlayModel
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
    case box = 1
  }

  /// `largestRadius` is the largest radius that can be drawn.
  ///
  /// `Double`. In pixels. Larger ones are replaced by this one. Only a small part of such a circle
  /// fits into a picture, and it looks almost straight.
  private static let largestRadius = 1e6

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
  /// `SIMD4<Float>`. In pixels. A box has half of its width, half of its height, and the radius of
  /// its corners.
  let numbers: SIMD4<Float>

  /// `kind` says what the numbers mean.
  ///
  /// `UInt32`. The number of a ``Kind``.
  let kind: UInt32

  /// `init(fading:)` creates an element that changes how much a whole layer covers.
  ///
  /// - Parameter opacity: `Double`. From 0 to 1.
  init(fading opacity: Double) {
    origin = .zero
    direction = [1, 0]
    area = .zero
    color = SIMD4(repeating: Float(opacity))
    numbers = .zero
    kind = Kind.everything.rawValue
  }

  /// `init(_:color:in:seenIn:)` creates an element from a shape.
  ///
  /// The result is `nil` for rings, lines and needles. Shapes that reach far beyond the region are
  /// made smaller where nobody can see it, because the graphics processor calculates places far
  /// away less exactly.
  ///
  /// - Parameters:
  ///   - shape: `DisplayShape`. The shape in units of its group.
  ///   - color: `SIMD4<Double>`. Light and opacity. The light is already multiplied.
  ///   - transform: `DisplayTransform`. Turns places in the group into pixels.
  ///   - region: `PixelRegion`. The part of the picture that can change.
  init?(
    _ shape: DisplayShape, color: SIMD4<Double>, in transform: DisplayTransform,
    seenIn region: PixelRegion
  ) {
    let box: (center: SIMD2<Double>, half: SIMD2<Double>, radius: Double)
    switch shape {
    case .rectangle(let center, let size, let cornerRadius):
      box = (center, size / 2, min(max(cornerRadius, 0), size.min() / 2))
    case .circle(let center, let radius):
      box = (center, SIMD2(repeating: radius), radius)
    case .ring, .line, .needle:
      return nil
    }
    let scale = transform.scale
    let right = transform.direction / scale
    let down = SIMD2(-right.y, right.x)
    let radius = min(box.radius * scale, Self.largestRadius)
    let reach = SIMD2(repeating: region.radius + radius + 1)
    let away = transform.place(of: box.center) - region.center
    let place = SIMD2(dot(away, right), dot(away, down))
    let low = pointwiseMax(place - box.half * scale, -reach)
    let high = pointwiseMin(place + box.half * scale, reach)
    let (center, half) = ((low + high) / 2, (high - low) / 2)
    origin = SIMD2<Float>(region.center + center.x * right + center.y * down)
    direction = SIMD2<Float>(right)
    area = SIMD4<Float>(SIMD4(-half.x, -half.y, half.x, half.y))
    self.color = SIMD4<Float>(color)
    numbers = SIMD4<Float>(SIMD4(half.x, half.y, radius, 0))
    kind = Kind.box.rawValue
  }

  /// `region` is the part of the picture that the element can change.
  ///
  /// `PixelRegion`. Can be larger than the picture, and is empty if the place is not known. Edges
  /// are softened, so a pixel changes if its middle is less than half a pixel away, measured along
  /// the element's own directions.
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
