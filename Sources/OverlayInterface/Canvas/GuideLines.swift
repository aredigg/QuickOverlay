// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import SwiftUI

/// `GuideLines` are lines at the thirds of a picture and around its safe part.
///
/// ## Purpose
///
/// Help the user to place items before anything is moved. Televisions can cut off what is outside
/// of the safe part.
struct GuideLines: View {
  /// `margin` is how far the safe part is from the edges.
  ///
  /// `Double`. In points.
  private let margin: Double

  /// `init(margin:)` creates the lines.
  ///
  /// - Parameter margin: `Double`. How far the safe part is from the edges, in points.
  init(margin: Double) {
    self.margin = margin
  }

  /// `body` is the lines.
  ///
  /// `some View`. Fills the space that it is given. They are bright with a dark edge, so they can
  /// be seen on every video. The mouse goes through them.
  var body: some View {
    GeometryReader { space in
      let lines = Path { path in
        let (width, height) = (space.size.width, space.size.height)
        for part in [1.0 / 3, 2.0 / 3] {
          path.move(to: CGPoint(x: part * width, y: 0))
          path.addLine(to: CGPoint(x: part * width, y: height))
          path.move(to: CGPoint(x: 0, y: part * height))
          path.addLine(to: CGPoint(x: width, y: part * height))
        }
        path.addRect(CGRect(origin: .zero, size: space.size).insetBy(dx: margin, dy: margin))
      }
      lines.stroke(.black.opacity(0.4), lineWidth: 2)
      lines.stroke(.white.opacity(0.7), lineWidth: 0.5)
    }
    .allowsHitTesting(false)
  }
}
