// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import AppKit
import SwiftUI

/// `AboutCommand` is the first item in the app menu, which opens the About window.
///
/// ## Purpose
///
/// The window of the system shows the version, but not that it is unfinished.
struct AboutCommand: Commands {
  /// `body` replaces the item of the system.
  ///
  /// `some Commands`. One menu item.
  var body: some Commands {
    CommandGroup(replacing: .appInfo) {
      Button("About QuickOverlay") {
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString")
        let stage = Self.stage(of: version as? String ?? "")
        NSApplication.shared.orderFrontStandardAboutPanel(
          options: stage.map { [.version: $0] } ?? [:])
      }
    }
  }

  /// `stage(of:)` names a version that is not finished.
  ///
  /// - Parameter version: `String`. The version of the app, such as `0.1.1`.
  /// - Returns: `String?`. A short text, or `nil` for a finished version.
  static func stage(of version: String) -> String? {
    version.hasPrefix("0.") ? String(localized: "Pre-release") : nil
  }
}
