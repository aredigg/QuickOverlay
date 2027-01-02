// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

/// `StepDirection` is where an arrow key moves something.
///
/// ## Purpose
///
/// The mouse is not exact enough to move an item by a single unit, and some people cannot use one.
public enum StepDirection: Sendable, CaseIterable {
  /// `left` is towards the left edge.
  case left

  /// `right` is towards the right edge.
  case right

  /// `up` is towards the upper edge.
  case up

  /// `down` is towards the lower edge.
  case down

  /// `way` is a step of one unit.
  ///
  /// `SIMD2<Double>`. To the right and down.
  var way: SIMD2<Double> {
    switch self {
    case .left: [-1, 0]
    case .right: [1, 0]
    case .up: [0, -1]
    case .down: [0, 1]
    }
  }
}
