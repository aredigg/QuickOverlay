// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import AppKit
import Testing

@testable import QuickOverlay

/// `LaunchTests` guards that the app starts in a usable state.
///
/// The tests run inside the finished app.
@MainActor @Suite struct LaunchTests {
  /// `anEmptyProjectOpens()` fails if no window with a project is visible five seconds after the
  /// start.
  @Test func anEmptyProjectOpens() async throws {
    let isOpen = {
      NSDocumentController.shared.documents.contains { document in
        document is ProjectDocument && document.windowForSheet?.isVisible == true
      }
    }
    let end = ContinuousClock.now + .seconds(5)
    while !isOpen() && ContinuousClock.now < end {
      try await Task.sleep(for: .milliseconds(20))
    }
    #expect(isOpen())
  }
}
