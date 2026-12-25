// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

/// `GaugeSpace` is the space that a gauge may use.
///
/// ## Purpose
///
/// The user can give an item any width and height. Every style decides here how large it can be
/// without leaving that space.
struct GaugeSpace {
  /// `size` is the width and the height.
  ///
  /// `SIMD2<Double>`. Both are zero if there is no space, or if a number is missing.
  let size: SIMD2<Double>

  /// `init(_:)` creates a space around the zero point.
  ///
  /// - Parameter size: `SIMD2<Double>`. The width and the height.
  init(_ size: SIMD2<Double>) {
    self.size = size.isFinite && size.min() > 0 ? size : .zero
  }

  /// `radius` is that of the largest circle that fits in.
  ///
  /// `Double`. Its middle is the zero point.
  var radius: Double { size.min() / 2 }

  /// `height(forWidth:)` finds the largest height for something that gets wider when it gets
  /// higher.
  ///
  /// Texts do not shrink evenly, because letters stand further apart when they are small. The
  /// width is therefore measured again until it fits.
  ///
  /// - Parameter width: `(Double) -> Double`. Tells how wide it would be at a certain height.
  /// - Returns: `Double`. The whole height, or less if there is not enough width.
  func height(forWidth width: (Double) -> Double) -> Double {
    var height = size.y
    while case let wanted = width(height), wanted > size.x {
      height *= 0.999 * size.x / wanted
    }
    return height
  }

  /// `panel(in:)` draws a panel that fills the space.
  ///
  /// - Parameter look: `GaugeLook`. The color and the corners.
  /// - Returns: `DisplayElement`. Its corners take at most a quarter of the shorter side.
  func panel(in look: GaugeLook) -> DisplayElement {
    .shape(
      .rectangle(
        center: .zero, size: size, cornerRadius: min(look.cornerRadius, size.min() / 4)),
      look.panel)
  }
}
