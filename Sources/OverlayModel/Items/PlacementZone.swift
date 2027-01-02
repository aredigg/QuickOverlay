// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

/// `PlacementZone` is one of the nine set positions on a picture.
///
/// ## Purpose
///
/// Most overlays only need the corners and the edges. They stay the same on a picture of every
/// shape.
struct PlacementZone: Hashable {
  /// `horizontal` is where it is from left to right.
  ///
  /// `ItemPlace.Anchor`. The left edge, the middle or the right edge.
  let horizontal: ItemPlace.Anchor

  /// `vertical` is where it is from top to bottom.
  ///
  /// `ItemPlace.Anchor`. The upper edge, the middle or the lower edge.
  let vertical: ItemPlace.Anchor

  /// `init(horizontal:vertical:)` chooses a position.
  ///
  /// - Parameters:
  ///   - horizontal: `ItemPlace.Anchor`. Where it is from left to right.
  ///   - vertical: `ItemPlace.Anchor`. Where it is from top to bottom.
  init(horizontal: ItemPlace.Anchor, vertical: ItemPlace.Anchor) {
    (self.horizontal, self.vertical) = (horizontal, vertical)
  }

  /// `init(at:in:)` finds the position that belongs to a point.
  ///
  /// The picture is divided into three times three equal parts.
  ///
  /// - Parameters:
  ///   - point: `SIMD2<Double>`. From the top left corner of the picture. Can be outside.
  ///   - space: `SIMD2<Double>`. The width and height of the picture.
  init(at point: SIMD2<Double>, in space: SIMD2<Double>) {
    func anchor(_ part: Double) -> ItemPlace.Anchor {
      part < 1.0 / 3 ? .start : part > 2.0 / 3 ? .end : .middle
    }
    self.init(horizontal: anchor(point.x / space.x), vertical: anchor(point.y / space.y))
  }

  /// `neighbor(_:)` is the position beside this one.
  ///
  /// - Parameter direction: `StepDirection`. On which side.
  /// - Returns: `PlacementZone?`. `nil` if this one is at the edge already.
  func neighbor(_ direction: StepDirection) -> PlacementZone? {
    func next(to anchor: ItemPlace.Anchor, by step: Double) -> ItemPlace.Anchor? {
      let all = ItemPlace.Anchor.allCases
      let place = all.firstIndex(of: anchor).map { $0 + Int(step) }
      return place.flatMap { all.indices.contains($0) ? all[$0] : nil }
    }
    guard let horizontal = next(to: horizontal, by: direction.way.x),
      let vertical = next(to: vertical, by: direction.way.y)
    else { return nil }
    return PlacementZone(horizontal: horizontal, vertical: vertical)
  }

  /// `rows(_:)` tells how many rows further a step goes in a stack at this position.
  ///
  /// - Parameter direction: `StepDirection`. Where the step goes.
  /// - Returns: `Int`. -1, 0 or 1. Stacks at the lower edge begin there, so up is further.
  func rows(_ direction: StepDirection) -> Int {
    Int(direction.way.y) * (vertical == .end ? -1 : 1)
  }
}
