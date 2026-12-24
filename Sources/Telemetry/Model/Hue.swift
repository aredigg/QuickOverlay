// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

/// `Hue` is one of the most frequent colors in a picture.
///
/// ## Purpose
///
/// Lets an item take the colors of the scene.
public struct Hue: Hashable, Sendable {
  /// `angle` is the place in the circle of colors.
  ///
  /// `Double`. In radians, with red at 0, green at a third of the circle, and blue at two thirds.
  public let angle: Double

  /// `weight` tells how much of the picture has this color.
  ///
  /// `Double`. From 0 to 1.
  public let weight: Double
}
