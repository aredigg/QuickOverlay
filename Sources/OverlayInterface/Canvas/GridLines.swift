// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import SwiftUI

/// `GridLines` are the cells that a picture is divided into.
///
/// ## Purpose
///
/// The user sees where an item can go while it is being moved.
struct GridLines: View {
  /// `counts` is how many cells there are.
  ///
  /// `SIMD2<Double>`. Columns and rows.
  private let counts: SIMD2<Double>

  /// `init(_:)` creates the lines.
  ///
  /// - Parameter counts: `SIMD2<Double>`. The number of columns and rows.
  init(_ counts: SIMD2<Double>) {
    self.counts = counts
  }

  /// `body` is the lines between the cells.
  ///
  /// `some View`. Fills the space that it is given. They are bright with a dark edge, so they can
  /// be seen on every video. The mouse goes through them.
  var body: some View {
    GeometryReader { space in
      let lines = Path { path in
        let (width, height) = (space.size.width, space.size.height)
        for column in stride(from: 1, to: counts.x, by: 1) {
          path.move(to: CGPoint(x: column / counts.x * width, y: 0))
          path.addLine(to: CGPoint(x: column / counts.x * width, y: height))
        }
        for row in stride(from: 1, to: counts.y, by: 1) {
          path.move(to: CGPoint(x: 0, y: row / counts.y * height))
          path.addLine(to: CGPoint(x: width, y: row / counts.y * height))
        }
      }
      lines.stroke(.black.opacity(0.3), lineWidth: 2)
      lines.stroke(.white.opacity(0.5), lineWidth: 0.5)
    }
    .allowsHitTesting(false)
  }
}
