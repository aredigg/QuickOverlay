// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import OverlayModel
import simd

/// `ExactShape` tells how much of each pixel a shape really covers.
///
/// ## Purpose
///
/// Asks many points in a pixel if they are inside of the shape, in the way that people describe it.
/// That is far too slow for drawing, but easy to understand, so the fast formulas are compared with
/// it.
struct ExactShape {
  /// `shape` is the shape to look at.
  ///
  /// `DisplayShape`. In units of its group.
  let shape: DisplayShape

  /// `transform` is where the group is in the picture.
  ///
  /// `DisplayTransform`. Turns places in the group into pixels.
  let transform: DisplayTransform

  /// `coverage(x:y:)` tells how much of a pixel is inside.
  ///
  /// - Parameters:
  ///   - x: `Int`. The column of the pixel.
  ///   - y: `Int`. The row of the pixel.
  /// - Returns: `Double`. From 0 to 1. Asks 256 points, or only 25 if they all agree. Some of these
  ///   are on the border, so a shape that hardly touches the pixel is noticed.
  func coverage(x: Int, y: Int) -> Double {
    let first = share(x: x, y: y, steps: (0...4).map { Double($0) / 4 })
    guard first > 0, first < 1 else { return first }
    return share(x: x, y: y, steps: (0..<16).map { (Double($0) + 0.5) / 16 })
  }

  /// `share(x:y:steps:)` tells how many points of a pixel are inside.
  ///
  /// - Parameters:
  ///   - x: `Int`. The column of the pixel.
  ///   - y: `Int`. The row of the pixel.
  ///   - steps: `[Double]`. Where the points are in each direction, from 0 to 1.
  /// - Returns: `Double`. From 0 to 1.
  private func share(x: Int, y: Int, steps: [Double]) -> Double {
    let size = transform.scale * transform.scale
    let down = SIMD2(-transform.direction.y, transform.direction.x)
    var count = 0
    for row in steps {
      for column in steps {
        let away = SIMD2(Double(x) + column, Double(y) + row) - transform.offset
        let place = SIMD2(dot(away, transform.direction), dot(away, down)) / size
        if contains(place) { count += 1 }
      }
    }
    return Double(count) / Double(steps.count * steps.count)
  }

  /// `contains(_:)` tells if a point is inside of the shape.
  ///
  /// - Parameter point: `SIMD2<Double>`. In units of the group.
  /// - Returns: `Bool`. `true` if it is.
  private func contains(_ point: SIMD2<Double>) -> Bool {
    switch shape {
    case .rectangle(let center, let size, let cornerRadius):
      let corner = abs(point - center) - size / 2
      let round = corner + cornerRadius
      return corner.max() <= 0 && (round.min() <= 0 || simd_length(round) <= cornerRadius)
    case .circle(let center, let radius):
      return simd_distance(point, center) <= radius
    case .ring(let center, let radius, let thickness, let start, let sweep, let ends):
      let away = point - center
      let angle = atan2(away.x, -away.y) - min(start, start + sweep)
      let turn = angle - 2 * .pi * (angle / (2 * .pi)).rounded(.down)
      let isInBand = abs(simd_length(away) - radius) <= thickness / 2
      return isInBand && turn <= abs(sweep)
        || ends == .round
          && [start, start + sweep].contains { angle in
            simd_distance(away, radius * [sin(angle), -cos(angle)]) <= thickness / 2
          }
    case .line(let from, let to, let thickness, let ends):
      let along = simd_normalize(to - from)
      let place = dot(point - from, along)
      let nearest = from + along * min(max(place, 0), simd_distance(from, to))
      let isBetween = place >= 0 && place <= simd_distance(from, to)
      return (ends == .round || isBetween) && simd_distance(point, nearest) <= thickness / 2
    case .needle(let from, let to, let width, let tip):
      let (along, length) = (simd_normalize(to - from), simd_distance(from, to))
      let place = SIMD2(dot(point - from, along), abs(simd_cross(point - from, along).z))
      let lean = (width - tip) / 2 / length
      let isBetween = place.x >= lean * width / 2 && place.x <= length + lean * tip / 2
      return simd_distance(point, from) <= width / 2 || simd_distance(point, to) <= tip / 2
        || isBetween && dot(place, [lean, (1 - lean * lean).squareRoot()]) <= width / 2
    }
  }
}
