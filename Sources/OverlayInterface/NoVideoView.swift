// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import SwiftUI

/// `NoVideoView` fills the window while no video is open.
///
/// ## Purpose
///
/// Tells that nothing is wrong. An empty window would look like a fault.
struct NoVideoView: View {
  /// `body` is a symbol with a short text.
  ///
  /// `some View`. Placed in the middle of the space it is given.
  var body: some View {
    ContentUnavailableView {
      Label(.noVideo, systemImage: "video")
    }
  }
}
