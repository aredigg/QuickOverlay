// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

#if os(macOS)
  import Foundation

  /// `StandardCommands` are commands of the menu bar that SwiftUI has no name for.
  ///
  /// ## Purpose
  ///
  /// The menus of macOS only know commands by their names in Objective-C. The compiler makes the
  /// name from this, so it cannot be spelled wrong in the code that uses it.
  @objc protocol StandardCommands {
    /// `selectAll(_:)` selects everything.
    ///
    /// - Parameter sender: `Any?`. The menu item.
    func selectAll(_ sender: Any?)
  }
#endif
