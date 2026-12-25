// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import AppKit
import OverlayFoundation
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

  /// `thousandsOfFilesCanBeOpen()` fails if a project with thousands of videos is too much for the
  /// app.
  ///
  /// macOS normally stops an app at 256 open files.
  @Test func thousandsOfFilesCanBeOpen() async throws {
    let place = try #require(Bundle.main.executableURL)
    var files: [DiskFile] = []
    while files.count < 5000 { files.append(try await DiskFile(place)) }
  }
}
