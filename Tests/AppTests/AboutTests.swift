// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import AppKit
import Testing

@testable import QuickOverlay

/// `AboutTests` guards that nobody mistakes an early version for a finished one.
///
/// The tests run inside the finished app.
@MainActor @Suite struct AboutTests {
  /// `texts(in:)` collects everything that can be read in a view.
  ///
  /// - Parameter view: `NSView`. The view to look through.
  /// - Returns: `[String]`. One text for each label, also in the views inside.
  private func texts(in view: NSView) -> [String] {
    let own = (view as? NSTextField).map { [$0.stringValue] } ?? []
    return own + view.subviews.flatMap(texts)
  }

  /// `theAboutWindowNamesTheStage()` fails if the menu does not open a window that tells which
  /// version this is and that it is not finished.
  @Test func theAboutWindowNamesTheStage() throws {
    let menu = try #require(NSApplication.shared.mainMenu?.items.first?.submenu)
    let before = Set(NSApplication.shared.windows)
    menu.performActionForItem(at: 0)
    let window = try #require(Set(NSApplication.shared.windows).subtracting(before).first)
    defer { window.close() }
    let version = try #require(
      Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String)
    #expect(
      texts(in: try #require(window.contentView)).contains { text in
        text.contains(version) && text.contains("Pre-release")
      })
  }

  /// `onlyVersionsBeforeTheFirstReleaseArePreReleases(_:_:)` fails if a finished version is called
  /// unfinished, or the other way round.
  ///
  /// - Parameters:
  ///   - version: `String`. The version of the app.
  ///   - isPreRelease: `Bool`. What the app should say about it.
  @Test(arguments: [("0.0.1", true), ("0.16.3", true), ("1.0.0", false), ("10.0.0", false)])
  func onlyVersionsBeforeTheFirstReleaseArePreReleases(_ version: String, _ isPreRelease: Bool) {
    #expect((AboutCommand.stage(of: version) != nil) == isPreRelease)
  }
}
