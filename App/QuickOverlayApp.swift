// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import OverlayInterface
import SwiftUI

/// `QuickOverlayApp` starts the app and decides which windows it has.
///
/// ## Purpose
///
/// Holds what exists only on the Mac. The content of the windows is shared code.
@main struct QuickOverlayApp: App {
  /// `body` describes the windows and the menus.
  ///
  /// `some Scene`. The main window.
  var body: some Scene {
    WindowGroup {
      NoVideoView()
    }
    .commands {
      AboutCommand()
    }
  }
}
