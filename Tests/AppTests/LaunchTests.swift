// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import AppKit
import Testing

/// `LaunchTests` guards that the app starts in a usable state.
///
/// The tests run inside the finished app.
@MainActor @Suite struct LaunchTests {
  /// `aWindowOpens()` fails if no window is visible five seconds after the start.
  @Test func aWindowOpens() async throws {
    let isOpen = { NSApplication.shared.windows.contains { $0.isVisible && $0.canBecomeMain } }
    let end = ContinuousClock.now + .seconds(5)
    while !isOpen() && ContinuousClock.now < end {
      try await Task.sleep(for: .milliseconds(20))
    }
    #expect(isOpen())
  }
}
