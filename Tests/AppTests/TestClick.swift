// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import AppKit
import Testing

/// `TestClick` uses the list in a window like somebody with a mouse.
///
/// ## Purpose
///
/// A button can look right and still do nothing. macOS gives these clicks to the window as if they
/// came from outside.
@MainActor struct TestClick {
  /// `window` gets the clicks.
  ///
  /// `NSWindow`. Contains a list. It does not have to be in front.
  private let window: NSWindow

  /// `init(in:)` prepares clicks.
  ///
  /// - Parameter window: `NSWindow`. The window with the list.
  init(in window: NSWindow) {
    self.window = window
  }

  /// `button(inRow:)` clicks the button at the end of a row.
  ///
  /// - Parameter row: `Int`. Counted from zero. Nothing happens if the row is not there yet.
  /// - Throws: `ExpectationFailedError` if macOS cannot make a click.
  func button(inRow row: Int) throws {
    guard let list = list(in: window.contentView), row < list.numberOfRows else { return }
    let frame = list.convert(list.rect(ofRow: row), to: nil)
    for kind in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
      let event = NSEvent.mouseEvent(
        with: kind, location: CGPoint(x: frame.maxX - 40, y: frame.midY), modifierFlags: [],
        timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
        context: nil, eventNumber: 0, clickCount: 1, pressure: 1)
      NSApplication.shared.postEvent(try #require(event), atStart: false)
    }
  }

  /// `list(in:)` looks for the list.
  ///
  /// - Parameter view: `NSView?`. Where to look.
  /// - Returns: `NSTableView?`. The first one. SwiftUI makes its lists with it.
  private func list(in view: NSView?) -> NSTableView? {
    view as? NSTableView ?? view?.subviews.lazy.compactMap(list).first
  }
}
