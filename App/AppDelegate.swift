// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import AppKit
import OverlayFoundation
import OverlayInterface

/// `AppDelegate` does what concerns the whole app, and not only one project.
///
/// ## Purpose
///
/// macOS tells it when the app starts, and the commands that work without a window end up here.
@MainActor final class AppDelegate: NSObject, NSApplicationDelegate {
  /// `applicationWillFinishLaunching(_:)` prepares the app before the first window opens.
  ///
  /// macOS adds its own commands to the menu bar afterwards, such as those for dictation and full
  /// screen.
  ///
  /// - Parameter notification: `Notification`. Says that the app starts.
  func applicationWillFinishLaunching(_ notification: Notification) {
    OpenFileLimit.raise()
    MenuBar().install(in: NSApplication.shared)
  }

  /// `application(_:open:)` adds the videos that were dropped on the symbol of the app, or that
  /// were opened with it in the Finder.
  ///
  /// They get a new project, unless there is one that is still empty. Projects do not end up here,
  /// because macOS opens them as documents.
  ///
  /// - Parameters:
  ///   - application: `NSApplication`. This app.
  ///   - urls: `[URL]`. Videos, and folders with videos.
  func application(_ application: NSApplication, open urls: [URL]) {
    let controller = NSDocumentController.shared
    let projects = controller.documents.compactMap { $0 as? ProjectDocument }
    let project =
      projects.first(where: \.workspace.isUnused)
      ?? (try? controller.openUntitledDocumentAndDisplay(true)) as? ProjectDocument
    project?.workspace.add(urls)
  }

  /// `applicationSupportsSecureRestorableState(_:)` lets macOS open the same windows again after a
  /// restart.
  ///
  /// - Parameter app: `NSApplication`. This app.
  /// - Returns: `Bool`. Always `true`: only data of known types is read back.
  func applicationSupportsSecureRestorableState(_ app: NSApplication) -> Bool {
    true
  }

  /// `showAbout(_:)` opens the window that tells which version this is.
  ///
  /// The window of the system shows the number, but not that the version is unfinished.
  ///
  /// - Parameter sender: `Any?`. The menu item.
  @objc func showAbout(_ sender: Any?) {
    let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString")
    let stage = Self.stage(of: version as? String ?? "")
    NSApplication.shared.orderFrontStandardAboutPanel(options: stage.map { [.version: $0] } ?? [:])
  }

  /// `showGuide(_:)` opens the guide in the browser.
  ///
  /// - Parameter sender: `Any?`. The menu item.
  @objc func showGuide(_ sender: Any?) {
    guard let guide = URL(string: "https://github.com/aredigg/QuickOverlay#readme") else { return }
    NSWorkspace.shared.open(guide)
  }

  /// `stage(of:)` names a version that is not finished.
  ///
  /// - Parameter version: `String`. The version of the app, such as `0.1.1`.
  /// - Returns: `String?`. A short text, or `nil` for a finished version.
  static func stage(of version: String) -> String? {
    version.hasPrefix("0.") ? String(localized: .preRelease) : nil
  }
}
