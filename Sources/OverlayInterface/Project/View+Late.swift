// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import SwiftUI

/// This extension keeps quick work from being seen.
extension View {
  /// `appearsLate()` lets a view appear only if it is still needed after half a second.
  ///
  /// Something that flashes disturbs more than a short time without a sign.
  ///
  /// - Returns: `some View`. It needs an animation around it.
  func appearsLate() -> some View {
    transition(
      AsymmetricTransition(
        insertion: OpacityTransition().animation(.default.delay(0.5)),
        removal: OpacityTransition()))
  }
}
