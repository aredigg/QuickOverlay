// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import SwiftUI

/// `DropFrame` is a frame around everything that takes files.
///
/// ## Purpose
///
/// Shows that dropping works here, before the user lets go.
struct DropFrame: View {
  /// `body` is a line in the color that the user has chosen for the Mac.
  ///
  /// `some View`. Fills the space it is given, follows the round corners of the window, and lets
  /// clicks through. Only the inner half of the line can be seen.
  var body: some View {
    ConcentricRectangle()
      .stroke(.tint, lineWidth: 8)
      .clipped()
      .allowsHitTesting(false)
      .accessibilityHidden(true)
  }
}
