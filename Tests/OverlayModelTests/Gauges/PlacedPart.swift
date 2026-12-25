// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import OverlayModel
import simd

/// `PlacedPart` is one thing in a display list, together with the space that it takes up.
///
/// ## Purpose
///
/// Gauges put things into groups inside of groups. Tests ask where something ends up, and what it
/// touches.
struct PlacedPart: Equatable {
  /// `element` is what is drawn.
  ///
  /// `DisplayElement`. Never a group.
  let element: DisplayElement

  /// `transform` is what all groups around the element do to it.
  ///
  /// `DisplayTransform`. Turns places in its group into places in the list.
  let transform: DisplayTransform

  /// `low` is the upper left corner of a rectangle around everything that can be seen of it.
  ///
  /// `SIMD2<Double>`. In units of the list.
  let low: SIMD2<Double>

  /// `high` is the lower right corner of a rectangle around everything that can be seen of it.
  ///
  /// `SIMD2<Double>`. In units of the list.
  let high: SIMD2<Double>

  /// `parts(of:in:)` finds everything in a list, also inside of groups.
  ///
  /// - Parameters:
  ///   - list: `DisplayList`. What a gauge wants drawn.
  ///   - transform: `DisplayTransform`. What the groups around the list do to it.
  /// - Returns: `[PlacedPart]`. From back to front. What lies outside of a clip is not counted.
  static func parts(
    of list: DisplayList, in transform: DisplayTransform = DisplayTransform()
  ) -> [PlacedPart] {
    list.elements.flatMap { element in
      guard case .group(let group) = element else {
        let places = corners(of: element).map(transform.place)
        return [
          PlacedPart(
            element: element, transform: transform,
            low: places.reduce(SIMD2(repeating: .infinity), pointwiseMin),
            high: places.reduce(SIMD2(repeating: -.infinity), pointwiseMax))
        ]
      }
      let inner = transform.placing(group.transform)
      let parts = parts(of: group.content, in: inner)
      guard let clip = group.clip else { return parts }
      let edge = corners(of: .shape(clip, .white)).map(inner.place)
      return parts.map { part in
        PlacedPart(
          element: part.element, transform: part.transform,
          low: pointwiseMax(part.low, edge.reduce(edge[0], pointwiseMin)),
          high: pointwiseMin(part.high, edge.reduce(edge[0], pointwiseMax)))
      }
    }
  }

  /// `text` is what the part says.
  ///
  /// `String?`. `nil` if it is no text.
  var text: String? {
    if case .text(let line, _, _) = element { line.text } else { nil }
  }

  /// `end` is where a text ends.
  ///
  /// `SIMD2<Double>?`. At the foot of the letters, in units of the list. `nil` if it is no text.
  var end: SIMD2<Double>? {
    guard case .text(let line, let place, _) = element else { return nil }
    return transform.place(of: place + [line.width, 0])
  }

  /// `middle` is the point in the middle of the part.
  ///
  /// `SIMD2<Double>`. In units of the list. For a text, this is the middle of its line, because a
  /// digit such as 1 does not fill its place evenly.
  var middle: SIMD2<Double> {
    var middle = (low + high) / 2
    if case .text(let line, let place, _) = element {
      middle.x = transform.place(of: place + [line.width / 2, 0]).x
    }
    return middle
  }

  /// `touches(_:)` tells if two parts share some space.
  ///
  /// - Parameter other: `PlacedPart`. Another part of the same list.
  /// - Returns: `Bool`. `true` if the rectangles around them overlap.
  func touches(_ other: PlacedPart) -> Bool {
    low.x < other.high.x && other.low.x < high.x && low.y < other.high.y && other.low.y < high.y
  }

  /// `corners(of:)` finds points around an element.
  ///
  /// - Parameter element: `DisplayElement`. A shape, an outline, a text or a picture.
  /// - Returns: `[SIMD2<Double>]`. Everything that is drawn lies between them. The ends of lines
  ///   are taken to be round, so there can be slightly too much space.
  private static func corners(of element: DisplayElement) -> [SIMD2<Double>] {
    func around(_ place: SIMD2<Double>, _ reach: SIMD2<Double>) -> [SIMD2<Double>] {
      [place - reach, place + reach, place + reach * [1, -1], place + reach * [-1, 1]]
    }
    func round(_ place: SIMD2<Double>, _ radius: Double) -> [SIMD2<Double>] {
      around(place, SIMD2(repeating: radius))
    }
    func outline(_ outline: Outline, at place: SIMD2<Double>) -> [SIMD2<Double>] {
      around(
        place + (outline.topLeft + outline.bottomRight) / 2,
        (outline.bottomRight - outline.topLeft) / 2)
    }
    return switch element {
    case .shape(.rectangle(let center, let size, _), _): around(center, size / 2)
    case .shape(.circle(let center, let radius), _): round(center, radius)
    case .shape(.ring(let center, let radius, let thickness, _, _, _), _):
      round(center, radius + thickness / 2)
    case .shape(.line(let from, let to, let thickness, _), _):
      round(from, thickness / 2) + round(to, thickness / 2)
    case .shape(.needle(let from, let to, let width, let tip), _):
      round(from, width / 2) + round(to, tip / 2)
    case .outline(let shape, let place, _): outline(shape, at: place)
    case .text(let line, let place, _):
      line.letters.flatMap { outline($0.outline, at: place + $0.position) }
        + line.pictures.flatMap { around(place + $0.center, $0.size / 2) }
    case .picture(_, let center, let size): around(center, size / 2)
    case .group: []
    }
  }
}
