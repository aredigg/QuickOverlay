// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import AppKit
import Testing

/// `TestClick` uses the list in a window like somebody with a mouse and a keyboard.
///
/// ## Purpose
///
/// A button can look right and still do nothing. macOS gives these clicks and keys to the window as
/// if they came from outside.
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
    guard let list = window.list, row < list.numberOfRows else { return }
    let frame = list.convert(list.rect(ofRow: row), to: nil)
    try click(CGPoint(x: frame.maxX - 40, y: frame.midY))
  }

  /// `select(row:)` clicks a row with the command key held down.
  ///
  /// It is then selected together with others. Without this key, the first click on a window that
  /// is not in front selects nothing.
  ///
  /// - Parameter row: `Int`. Counted from zero. It must be there.
  /// - Throws: `ExpectationFailedError` if there is no list, or if macOS cannot make a click.
  func select(row: Int) throws {
    let list = try #require(window.list)
    let frame = list.convert(list.rect(ofRow: row), to: nil)
    try click(CGPoint(x: frame.midX, y: frame.midY), holding: .command)
  }

  /// `deleteKey()` presses the key that deletes.
  ///
  /// - Throws: `ExpectationFailedError` if macOS cannot press it.
  func deleteKey() throws {
    let event = NSEvent.keyEvent(
      with: .keyDown, location: .zero, modifierFlags: [],
      timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
      context: nil, characters: "\u{7F}", charactersIgnoringModifiers: "\u{7F}", isARepeat: false,
      keyCode: 51)
    window.sendEvent(try #require(event))
  }

  /// `menu(at:)` opens the menu at the mouse, without showing it.
  ///
  /// - Parameter row: `Int`. Counted from zero. If there is no such row, it is the empty place
  ///   below the last one.
  /// - Returns: `[String]`. The commands. An empty text stands for a line.
  /// - Throws: `ExpectationFailedError` if there is no list, or if macOS cannot make a click.
  func menu(at row: Int) throws -> [String] {
    let list = try #require(window.list)
    let frame = list.convert(list.rect(ofRow: min(row, list.numberOfRows - 1)), to: nil)
    let place = CGPoint(x: frame.midX, y: row < list.numberOfRows ? frame.midY : frame.minY - 40)
    return list.menu(for: try event(.rightMouseDown, at: place))?.items.map(\.title) ?? []
  }

  /// `click(_:holding:)` clicks.
  ///
  /// - Parameters:
  ///   - place: `CGPoint`. The place in the window.
  ///   - keys: `NSEvent.ModifierFlags`. The keys that are held down.
  /// - Throws: `ExpectationFailedError` if macOS cannot make a click.
  private func click(_ place: CGPoint, holding keys: NSEvent.ModifierFlags = []) throws {
    for kind in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
      NSApplication.shared.postEvent(try event(kind, at: place, holding: keys), atStart: false)
    }
  }

  /// `event(_:at:holding:)` is one half of a click.
  ///
  /// - Parameters:
  ///   - kind: `NSEvent.EventType`. What happens with the button.
  ///   - place: `CGPoint`. The place in the window.
  ///   - keys: `NSEvent.ModifierFlags`. The keys that are held down.
  /// - Returns: `NSEvent`. As it would come from a real mouse.
  /// - Throws: `ExpectationFailedError` if macOS cannot make it.
  private func event(
    _ kind: NSEvent.EventType, at place: CGPoint, holding keys: NSEvent.ModifierFlags = []
  ) throws -> NSEvent {
    try #require(
      NSEvent.mouseEvent(
        with: kind, location: place, modifierFlags: keys,
        timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
        context: nil, eventNumber: 0, clickCount: 1, pressure: 1))
  }
}

extension NSWindow {
  /// `list` is the list of recordings.
  ///
  /// `NSOutlineView?`. SwiftUI makes its lists with it. `nil` if there is no recording.
  var list: NSOutlineView? { contentView.flatMap(list) }

  /// `list(in:)` looks for the list.
  ///
  /// - Parameter view: `NSView`. Where to look.
  /// - Returns: `NSOutlineView?`. The first one.
  private func list(in view: NSView) -> NSOutlineView? {
    view as? NSOutlineView ?? view.subviews.lazy.compactMap(list).first
  }
}
