// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import AppKit
import OverlayInterface
import SwiftUI

/// `VideoWindow` is the window of a project that only shows the video.
///
/// ## Purpose
///
/// It can stand on another display, or fill one. The window of the project stays as it is
/// meanwhile, so that everything can still be changed there.
final class VideoWindow: NSWindowController, NSWindowDelegate {
  /// `workspace` is what the project shows.
  ///
  /// `ProjectWorkspace`. It is told when the window is gone.
  private let workspace: ProjectWorkspace

  /// `isOnlyFull` tells if the window was opened for the full screen.
  ///
  /// `Bool`. It is closed then as soon as the user leaves the full screen.
  private var isOnlyFull = false

  /// `isFull` tells if the video fills a display.
  ///
  /// `Bool`. `true` as soon as the window is on its way there.
  private(set) var isFull = false

  /// `switchFullScreen` lets the window fill the display, or ends this.
  ///
  /// `() -> Void`. Asks macOS, which tells when it has happened. Tests must not take the display
  /// away from the user, so they only pretend.
  lazy var switchFullScreen: () -> Void = { [weak self] in self?.window?.toggleFullScreen(nil) }

  /// `init(for:beside:)` creates the window, without showing it.
  ///
  /// - Parameters:
  ///   - workspace: `ProjectWorkspace`. What the project shows.
  ///   - neighbor: `NSWindow?`. The window of the project. If there is another display, the new
  ///     window is there.
  init(for workspace: ProjectWorkspace, beside neighbor: NSWindow?) {
    self.workspace = workspace
    let window = NSWindow(
      contentViewController: NSHostingController(rootView: VideoView(workspace)))
    window.styleMask.insert(.fullSizeContentView)
    window.titlebarAppearsTransparent = true
    window.titleVisibility = .hidden
    window.isMovableByWindowBackground = true
    window.backgroundColor = .black
    window.appearance = NSAppearance(named: .darkAqua)
    window.collectionBehavior = .fullScreenPrimary
    window.contentMinSize = NSSize(width: 480, height: 270)
    super.init(window: window)
    window.delegate = self
    let displays = NSScreen.screens.map(\.visibleFrame)
    if let home = neighbor?.screen?.visibleFrame ?? displays.first {
      window.setFrame(Self.frame(among: displays, home: home), display: false)
    }
  }

  /// `init(coder:)` is for windows from files.
  ///
  /// There are no such files, so it never creates a window.
  ///
  /// - Parameter coder: `NSCoder`. Not used.
  required init?(coder: NSCoder) { nil }

  /// `frame(among:home:)` finds the best place for a new window.
  ///
  /// - Parameters:
  ///   - displays: `[NSRect]`. The places that the displays have for windows.
  ///   - home: `NSRect`. The one with the window of the project.
  /// - Returns: `NSRect`. In the middle of another display if there is one. Otherwise, it is in the
  ///   upper right corner, and covers less.
  static func frame(among displays: [NSRect], home: NSRect) -> NSRect {
    let other = displays.first { $0 != home }
    let display = other ?? home
    let share = other == nil ? 0.4 : 0.8
    let width = min(display.width * share, display.height * share * 16 / 9)
    let size = NSSize(width: max(480, width), height: max(270, width * 9 / 16))
    let corner =
      other == nil
      ? NSPoint(x: display.maxX - size.width, y: display.maxY - size.height)
      : NSPoint(x: display.midX - size.width / 2, y: display.midY - size.height / 2)
    return NSRect(origin: corner, size: size)
  }

  /// `windowTitle(forDocumentDisplayName:)` names the window in the menu "Window".
  ///
  /// - Parameter displayName: `String`. The name of the project.
  /// - Returns: `String`. Cannot be mistaken for the window of the project.
  override func windowTitle(forDocumentDisplayName displayName: String) -> String {
    String(localized: .videoWindowTitle(project: displayName))
  }

  /// `open(isFull:)` shows the window, or brings it to the front.
  ///
  /// - Parameter isFull: `Bool`. `true` to let the video fill the display.
  func open(isFull: Bool) {
    if window?.isVisible != true { isOnlyFull = isFull }
    workspace.preview.isSeenTwice = true
    showWindow(nil)
    if isFull, !self.isFull { switchFullScreen() }
  }

  /// `leaveFullScreen()` lets the video be in an ordinary window again.
  func leaveFullScreen() {
    if isFull { switchFullScreen() }
  }

  /// `keyDown(with:)` leaves the full screen when the user presses Esc.
  ///
  /// - Parameter event: `NSEvent`. A key that is of no use for the video.
  override func keyDown(with event: NSEvent) {
    if isFull, event.charactersIgnoringModifiers == "\u{1B}" {
      leaveFullScreen()
    } else {
      super.keyDown(with: event)
    }
  }

  /// `windowWillEnterFullScreen(_:)` remembers that the video fills the display.
  ///
  /// - Parameter notification: `Notification`. Not needed.
  func windowWillEnterFullScreen(_ notification: Notification) { isFull = true }

  /// `windowDidFailToEnterFullScreen(_:)` remembers that the window is as before.
  ///
  /// - Parameter window: `NSWindow`. This one.
  func windowDidFailToEnterFullScreen(_ window: NSWindow) { isFull = false }

  /// `windowDidExitFullScreen(_:)` closes the window, if it was only opened for the full screen.
  ///
  /// - Parameter notification: `Notification`. Not needed.
  func windowDidExitFullScreen(_ notification: Notification) {
    isFull = false
    if isOnlyFull { close() }
  }

  /// `windowWillClose(_:)` ends the work for this window.
  ///
  /// - Parameter notification: `Notification`. Not needed.
  func windowWillClose(_ notification: Notification) {
    workspace.preview.isSeenTwice = false
    isFull = false
  }
}
