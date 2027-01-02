// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

/// `ItemPlace` is where an item is on the picture.
///
/// ## Purpose
///
/// The place is measured from the nearest edge or from the middle. An item in a corner therefore
/// stays in its corner when the same project has a wide video and one that is high.
public struct ItemPlace: Codable, Hashable, Sendable {
  /// `Anchor` is what the place is measured from, in one direction.
  ///
  /// ## Purpose
  ///
  /// The same three are used from left to right and from top to bottom.
  enum Anchor: String, Codable, CaseIterable {
    /// `start` is the left or the upper edge.
    case start

    /// `middle` is the middle between both edges.
    case middle

    /// `end` is the right or the lower edge.
    case end
  }

  /// `horizontal` is what the place is measured from, from left to right.
  ///
  /// `Anchor`. The one that was nearest when the item was placed.
  let horizontal: Anchor

  /// `vertical` is what the place is measured from, from top to bottom.
  ///
  /// `Anchor`. The one that was nearest when the item was placed.
  let vertical: Anchor

  /// `x` is how far the middle of the item is from `horizontal`.
  ///
  /// `Double`. To the right, in units of 1/1080 of the shorter side of the picture.
  private let x: Double

  /// `y` is how far the middle of the item is from `vertical`.
  ///
  /// `Double`. Downwards, in the same units.
  private let y: Double

  /// `init(_:in:)` notes a place on a picture.
  ///
  /// - Parameters:
  ///   - point: `SIMD2<Double>`. Where the middle of the item is, from the top left corner.
  ///   - space: `SIMD2<Double>`. The width and height of the picture.
  public init(_ point: SIMD2<Double>, in space: SIMD2<Double>) {
    (horizontal, x) = Self.nearest(to: point.x, in: space.x)
    (vertical, y) = Self.nearest(to: point.y, in: space.y)
  }

  /// `init(_:)` is exactly at an edge, in a corner or in the middle.
  ///
  /// - Parameter zone: `PlacementZone`. Which of them.
  init(_ zone: PlacementZone) {
    (horizontal, vertical, x, y) = (zone.horizontal, zone.vertical, 0, 0)
  }

  /// `nearest(to:in:)` finds out what to measure a place from.
  ///
  /// - Parameters:
  ///   - place: `Double`. The distance from the left or upper edge.
  ///   - length: `Double`. The width or height of the picture.
  /// - Returns: `(Anchor, Double)`. The nearest one, and how far the place is from it.
  private static func nearest(to place: Double, in length: Double) -> (Anchor, Double) {
    if place < length / 4 { return (.start, place) }
    if place > length * 3 / 4 { return (.end, place - length) }
    return (.middle, place - length / 2)
  }

  /// `point(in:)` finds the place on a picture.
  ///
  /// - Parameter space: `SIMD2<Double>`. The width and height of the picture. It can have another
  ///   shape than the one that the item was placed on.
  /// - Returns: `SIMD2<Double>`. Where the middle of the item is, from the top left corner.
  public func point(in space: SIMD2<Double>) -> SIMD2<Double> {
    [Self.start(of: horizontal, in: space.x) + x, Self.start(of: vertical, in: space.y) + y]
  }

  /// `start(of:in:)` tells where an edge or the middle is.
  ///
  /// - Parameters:
  ///   - anchor: `Anchor`. The edge or the middle.
  ///   - length: `Double`. The width or height of the picture.
  /// - Returns: `Double`. The distance from the left or upper edge.
  private static func start(of anchor: Anchor, in length: Double) -> Double {
    switch anchor {
    case .start: 0
    case .middle: length / 2
    case .end: length
    }
  }

  /// `isPossible` tells if the numbers can be used.
  ///
  /// `Bool`. `false` if a file was damaged.
  var isPossible: Bool { max(x.magnitude, y.magnitude) < 1_000_000 }
}
