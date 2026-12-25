// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import OverlayModel
import simd

/// `ShapePlacer` works out where shapes are in the picture.
///
/// ## Purpose
///
/// Display lists describe a shape in the way that is easy to say, such as both ends of a line. The
/// graphics processor needs numbers that keep its work for each pixel short. Everything that can be
/// calculated once for a shape is calculated here.
struct ShapePlacer {
  /// `largestRadius` is the largest radius that a corner can have.
  ///
  /// `Double`. In pixels. Larger ones are replaced by this one. Only a small part of such a corner
  /// fits into a picture, and it looks almost straight.
  private static let largestRadius = 1e6

  /// `smallestCircle` is the radius of the smallest circle that is drawn as one.
  ///
  /// `Double`. In pixels. Nobody can tell a smaller one from a square with the same area, and the
  /// part of a pixel that a square covers is known exactly.
  private static let smallestCircle = 0.9

  /// `transform` turns places in the group into pixels.
  ///
  /// `DisplayTransform`. All groups around the shape are included.
  let transform: DisplayTransform

  /// `region` is the part of the picture that can change.
  ///
  /// `PixelRegion`. Shapes that reach far beyond it are made smaller there.
  let region: PixelRegion

  /// `color` is the light and the opacity of the shapes.
  ///
  /// `SIMD4<Double>`. The light is already multiplied by the opacity.
  let color: SIMD4<Double>

  /// `element(for:)` prepares a shape for the graphics processor.
  ///
  /// - Parameter shape: `DisplayShape`. The shape in units of its group.
  /// - Returns: `DrawnElement`. The shape in pixels. Its region is empty if its place is not known.
  func element(for shape: DisplayShape) -> DrawnElement {
    let scale = transform.scale
    switch shape {
    case .rectangle(let center, let size, let cornerRadius):
      let radius = min(max(cornerRadius, 0), size.min() / 2)
      return box(
        center: transform.place(of: center), half: size / 2 * scale, radius: radius * scale,
        right: turned([1, 0]))
    case .circle(let center, let radius):
      return circle(center: transform.place(of: center), radius: radius * scale)
    case .ring(let center, let radius, let thickness, let start, let sweep, let ends):
      let ring = SIMD2(radius, thickness / 2) * scale
      return self.ring(
        center: transform.place(of: center), radius: ring.x, half: ring.y, start: start,
        sweep: sweep, ends: ends)
    case .line(let from, let to, let thickness, let ends):
      return line(
        from: transform.place(of: from), to: transform.place(of: to), half: thickness / 2 * scale,
        ends: ends)
    case .needle(let from, let to, let width, let tip):
      return needle(
        from: transform.place(of: from), to: transform.place(of: to), wide: width / 2 * scale,
        tip: tip / 2 * scale)
    }
  }

  /// `element(for:at:in:)` prepares an outline for the graphics processor.
  ///
  /// - Parameters:
  ///   - outline: `Outline`. The shape in units of its group.
  ///   - place: `SIMD2<Double>`. Where its zero point goes.
  ///   - grid: `OutlineGrid`. Its cells.
  /// - Returns: `DrawnElement`. The outline in pixels. Where the cells are in memory is still
  ///   missing.
  func element(
    for outline: Outline, at place: SIMD2<Double>, in grid: OutlineGrid
  ) -> DrawnElement {
    let scale = transform.scale
    let area = SIMD4(lowHalf: outline.topLeft, highHalf: outline.bottomRight) * scale
    return element(
      .outline, origin: transform.place(of: place), right: turned([1, 0]), area: area,
      numbers: SIMD4(Double(grid.columns), Double(grid.rows), grid.margin * scale, 0))
  }

  /// `element(for:center:size:)` prepares an image for the graphics processor.
  ///
  /// - Parameters:
  ///   - levels: `ImageLevels`. The sizes in which the image is kept.
  ///   - center: `SIMD2<Double>`. Where its middle goes.
  ///   - size: `SIMD2<Double>`. The width and height that it fills.
  /// - Returns: `DrawnElement`. The image in pixels. Where it is in memory is still missing.
  func element(
    for levels: ImageLevels, center: SIMD2<Double>, size: SIMD2<Double>
  ) -> DrawnElement {
    let size = size * transform.scale
    return element(
      .image, origin: transform.place(of: center), right: turned([1, 0]),
      area: SIMD4(lowHalf: -size / 2, highHalf: size / 2), numbers: levels.numbers(for: size))
  }

  /// `box(center:half:radius:right:)` prepares a rectangle whose corners can be round.
  ///
  /// The graphics processor calculates places far away less exactly. A side that is far outside of
  /// the region is therefore moved closer to it, where still nobody can see it.
  ///
  /// - Parameters:
  ///   - center: `SIMD2<Double>`. The middle, in pixels.
  ///   - half: `SIMD2<Double>`. Half of the width and half of the height, in pixels.
  ///   - radius: `Double`. The radius of the corners, in pixels.
  ///   - right: `SIMD2<Double>`. Where the rectangle's own direction to the right points. Its
  ///     length is 1.
  /// - Returns: `DrawnElement`. The rectangle.
  private func box(
    center: SIMD2<Double>, half: SIMD2<Double>, radius: Double, right: SIMD2<Double>
  ) -> DrawnElement {
    let down = SIMD2(-right.y, right.x)
    let radius = min(radius, Self.largestRadius)
    let reach = SIMD2(repeating: region.radius + radius + 1)
    let away = center - region.center
    let place = SIMD2(dot(away, right), dot(away, down))
    let low = pointwiseMax(place - half, -reach)
    let high = pointwiseMin(place + half, reach)
    let (middle, seen) = ((low + high) / 2, (high - low) / 2)
    return element(
      .box, origin: region.center + middle.x * right + middle.y * down, right: right,
      area: SIMD4(-seen.x, -seen.y, seen.x, seen.y), numbers: SIMD4(seen.x, seen.y, radius, 0))
  }

  /// `circle(center:radius:)` prepares a filled circle.
  ///
  /// - Parameters:
  ///   - center: `SIMD2<Double>`. The middle, in pixels.
  ///   - radius: `Double`. In pixels.
  /// - Returns: `DrawnElement`. A rectangle that is as round as possible, or a small square.
  private func circle(center: SIMD2<Double>, radius: Double) -> DrawnElement {
    let isSquare = radius < Self.smallestCircle
    let half = isSquare ? radius * Double.pi.squareRoot() / 2 : radius
    return box(
      center: center, half: SIMD2(repeating: half), radius: isSquare ? 0 : half, right: [1, 0])
  }

  /// `line(from:to:half:ends:)` prepares a straight line.
  ///
  /// - Parameters:
  ///   - from: `SIMD2<Double>`. One end, in pixels.
  ///   - to: `SIMD2<Double>`. The other end, in pixels.
  ///   - half: `Double`. Half of the thickness, in pixels.
  ///   - ends: `DisplayShape.Ends`. How it stops at both ends.
  /// - Returns: `DrawnElement`. A turned rectangle, or a circle if the line has no length.
  private func line(
    from: SIMD2<Double>, to: SIMD2<Double>, half: Double, ends: DisplayShape.Ends
  ) -> DrawnElement {
    let center = (from + to) / 2
    let length = hypot(to.x - from.x, to.y - from.y)
    guard length > 0 else { return circle(center: center, radius: half) }
    let isRound = ends == .round
    return box(
      center: center, half: [length / 2 + (isRound ? half : 0), half], radius: isRound ? half : 0,
      right: (to - from) / length)
  }

  /// `ring(center:radius:half:start:sweep:ends:)` prepares a ring or a part of one.
  ///
  /// Its own direction to the right points at the middle of the part. Both ends are then at the
  /// same angle from there, which saves work for each pixel.
  ///
  /// - Parameters:
  ///   - center: `SIMD2<Double>`. The middle of the ring, in pixels.
  ///   - radius: `Double`. From there to the middle of the band, in pixels.
  ///   - half: `Double`. Half of the thickness, in pixels.
  ///   - start: `Double`. The angle where the part begins, in radians clockwise from the top.
  ///   - sweep: `Double`. The angle from there to its end.
  ///   - ends: `DisplayShape.Ends`. How it stops at both ends.
  /// - Returns: `DrawnElement`. The ring.
  private func ring(
    center: SIMD2<Double>, radius: Double, half: Double, start: Double, sweep: Double,
    ends: DisplayShape.Ends
  ) -> DrawnElement {
    let middle = start + sweep / 2
    let right = turned([sin(middle), -cos(middle)])
    let angle = min(abs(sweep) / 2, .pi)
    let end = SIMD2(cos(angle), sin(angle))
    let isRound = ends == .round
    let (inner, outer) = (max(radius - half, 0), radius + half)
    let left = isRound ? radius * end.x - half : (end.x < 0 ? outer : inner) * end.x
    let side = end.x < 0 ? outer : isRound ? radius * end.y + half : outer * end.y
    let band = isRound ? SIMD2(radius, half) : SIMD2(inner, outer)
    return element(
      isRound ? .roundRing : .flatRing, origin: center, right: right,
      area: SIMD4(left, -side, outer, side), numbers: SIMD4(lowHalf: band, highHalf: end))
  }

  /// `needle(from:to:wide:tip:)` prepares a line that is wider at one end.
  ///
  /// - Parameters:
  ///   - from: `SIMD2<Double>`. The wide end, in pixels.
  ///   - to: `SIMD2<Double>`. The other end, in pixels.
  ///   - wide: `Double`. Half of the width at the wide end, in pixels.
  ///   - tip: `Double`. Half of the width at the other end, in pixels.
  /// - Returns: `DrawnElement`. The needle, or a circle if one end is so wide that it contains the
  ///   other.
  private func needle(
    from: SIMD2<Double>, to: SIMD2<Double>, wide: Double, tip: Double
  ) -> DrawnElement {
    let length = hypot(to.x - from.x, to.y - from.y)
    let difference = wide - tip
    guard abs(difference) < length else {
      return circle(center: difference > 0 ? from : to, radius: max(wide, tip))
    }
    let lean = difference / length
    let slope = lean / (1 - lean * lean).squareRoot()
    let side = max(wide, tip)
    return element(
      .needle, origin: from, right: (to - from) / length,
      area: SIMD4(-wide, -side, length + tip, side), numbers: SIMD4(wide, tip, length, slope))
  }

  /// `turned(_:)` turns a direction in the group into one in the picture.
  ///
  /// - Parameter direction: `SIMD2<Double>`. To the right and down. Its length must be 1.
  /// - Returns: `SIMD2<Double>`. The same direction in the picture. Its length is 1.
  private func turned(_ direction: SIMD2<Double>) -> SIMD2<Double> {
    let right = transform.direction / transform.scale
    return direction.x * right + direction.y * SIMD2(-right.y, right.x)
  }

  /// `element(_:origin:right:area:numbers:)` puts all numbers together.
  ///
  /// - Parameters:
  ///   - kind: `DrawnElement.Kind`. What the numbers mean.
  ///   - origin: `SIMD2<Double>`. The zero point, in pixels.
  ///   - right: `SIMD2<Double>`. Where the shape's own direction to the right points.
  ///   - area: `SIMD4<Double>`. Left, top, right and bottom from the zero point, in pixels.
  ///   - numbers: `SIMD4<Double>`. What describes the shape.
  /// - Returns: `DrawnElement`. The same with fewer digits, in the color of the shapes.
  private func element(
    _ kind: DrawnElement.Kind, origin: SIMD2<Double>, right: SIMD2<Double>, area: SIMD4<Double>,
    numbers: SIMD4<Double>
  ) -> DrawnElement {
    DrawnElement(
      origin: SIMD2<Float>(origin), direction: SIMD2<Float>(right), area: SIMD4<Float>(area),
      color: SIMD4<Float>(color), numbers: SIMD4<Float>(numbers), kind: kind.rawValue)
  }
}
