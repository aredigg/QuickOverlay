// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import AppKit

/// `QuickOverlayApp` starts the app.
///
/// ## Purpose
///
/// Holds nothing but the start. The content of the windows is shared code, and what exists only on
/// the Mac is in the other files of this folder.
@main enum QuickOverlayApp {
  /// `main()` runs the app until the user quits.
  @MainActor static func main() {
    let delegate = AppDelegate()
    NSApplication.shared.delegate = delegate
    withExtendedLifetime(delegate) { NSApplication.shared.run() }
  }
}
