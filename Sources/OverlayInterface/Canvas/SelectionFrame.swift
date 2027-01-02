// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import SwiftUI

/// `SelectionFrame` is the line around a selected item.
///
/// ## Purpose
///
/// Can be seen on every video, because it is bright inside and dark outside.
struct SelectionFrame: View {
  /// `body` is the line.
  ///
  /// `some View`. Fills the space that it is given. The mouse goes through it.
  var body: some View {
    Rectangle()
      .strokeBorder(.tint, lineWidth: 2)
      .padding(-1)
      .overlay { Rectangle().stroke(.black.opacity(0.5), lineWidth: 1).padding(-1.5) }
      .allowsHitTesting(false)
  }
}
