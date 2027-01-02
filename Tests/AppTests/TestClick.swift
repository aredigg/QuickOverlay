// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import AppKit
import Testing

@testable import OverlayInterface
@testable import QuickOverlay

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

  /// `drag(from:to:)` takes hold of the slider below the video, and moves it.
  ///
  /// - Parameters:
  ///   - start: `Double`. A place between the button before the slider and the menu behind it. 0 is
  ///     at the button, and 1 at the menu.
  ///   - end: `Double`. The place where the slider is held.
  /// - Throws: `ExpectationFailedError` if there is no slider, or if macOS cannot move the mouse.
  func drag(from start: Double, to end: Double) throws {
    let application = NSApplication.shared
    application.postEvent(try event(.leftMouseDown, at: try slider(at: start)), atStart: false)
    application.postEvent(try event(.leftMouseDragged, at: try slider(at: end)), atStart: false)
  }

  /// `drag(from:to:)` takes hold of something, moves it and lets it go.
  ///
  /// - Parameters:
  ///   - start: `CGPoint`. Where the mouse is pressed, from the bottom left corner of the window.
  ///   - end: `CGPoint`. Where it is released.
  /// - Throws: `ExpectationFailedError` if macOS cannot make the events.
  func drag(from start: CGPoint, to end: CGPoint) throws {
    let way: [(NSEvent.EventType, CGPoint)] = [
      (.leftMouseDown, start), (.leftMouseDragged, end), (.leftMouseUp, end),
    ]
    for (kind, place) in way {
      NSApplication.shared.postEvent(try event(kind, at: place), atStart: false)
    }
  }

  /// `release(at:)` lets go of the slider below the video.
  ///
  /// - Parameter place: `Double`. Where it is held. 0 is at the button before the slider, and 1 at
  ///   the menu behind it.
  /// - Throws: `ExpectationFailedError` if there is no slider, or if macOS cannot move the mouse.
  func release(at place: Double) throws {
    NSApplication.shared.postEvent(
      try event(.leftMouseUp, at: try slider(at: place)), atStart: false)
  }

  /// `slider(at:)` finds the slider below the video.
  ///
  /// - Parameter place: `Double`. 0 is at the button before the slider, and 1 at the menu behind
  ///   it.
  /// - Returns: `CGPoint`. The place in the window.
  /// - Throws: `ExpectationFailedError` if there are not as many buttons as expected.
  private func slider(at place: Double) throws -> CGPoint {
    let frames = window.playbackButtons.map { $0.convert($0.bounds, to: nil) }
    try #require(frames.count == 4)
    let (start, end) = (frames[2].maxX, frames[3].minX)
    return CGPoint(x: start + (end - start) * place, y: frames[2].midY)
  }

  /// `hold(_:)` holds keys such as Command down, and lets go all others.
  ///
  /// - Parameter keys: `NSEvent.ModifierFlags`. The keys. Empty to let go all of them.
  /// - Throws: `ExpectationFailedError` if macOS cannot make the event.
  func hold(_ keys: NSEvent.ModifierFlags) throws {
    NSApplication.shared.postEvent(
      try #require(
        NSEvent.keyEvent(
          with: .flagsChanged, location: .zero, modifierFlags: keys,
          timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
          context: nil, characters: "", charactersIgnoringModifiers: "", isARepeat: false,
          keyCode: 55)), atStart: false)
  }

  /// `press(_:isHeld:)` presses a key.
  ///
  /// The whole app gets it, so it can also choose a command in the menu bar.
  ///
  /// - Parameters:
  ///   - key: `TestKey`. The key.
  ///   - isHeld: `Bool`. `true` if it was pressed before, and is still held down.
  /// - Throws: `ExpectationFailedError` if macOS cannot press it.
  func press(_ key: TestKey, isHeld: Bool = false) throws {
    NSApplication.shared.sendEvent(try event(for: key, isHeld: isHeld))
  }

  /// `release(_:)` lets go of a key.
  ///
  /// - Parameter key: `TestKey`. The key.
  /// - Throws: `ExpectationFailedError` if macOS cannot do that.
  func release(_ key: TestKey) throws {
    NSApplication.shared.sendEvent(try event(for: key, isHeld: false, .keyUp))
  }

  /// `event(for:isHeld:_:)` is what macOS tells an app about a key.
  ///
  /// - Parameters:
  ///   - key: `TestKey`. The key.
  ///   - isHeld: `Bool`. `true` if it was pressed before, and is still held down.
  ///   - type: `NSEvent.EventType`. Whether it is pressed or released.
  /// - Returns: `NSEvent`. As it would come from a real keyboard.
  /// - Throws: `ExpectationFailedError` if macOS cannot make it.
  func event(
    for key: TestKey, isHeld: Bool, _ type: NSEvent.EventType = .keyDown
  ) throws -> NSEvent {
    try #require(
      NSEvent.keyEvent(
        with: type, location: .zero, modifierFlags: key.flags,
        timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
        context: nil, characters: key.text, charactersIgnoringModifiers: key.text,
        isARepeat: isHeld, keyCode: key.code))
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

  /// `click(_:holding:times:)` clicks.
  ///
  /// - Parameters:
  ///   - place: `CGPoint`. The place in the window.
  ///   - keys: `NSEvent.ModifierFlags`. The keys that are held down.
  ///   - times: `Int`. How often. 2 for a double-click.
  /// - Throws: `ExpectationFailedError` if macOS cannot make a click.
  func click(
    _ place: CGPoint, holding keys: NSEvent.ModifierFlags = [], times: Int = 1
  ) throws {
    for count in 1...times {
      for kind in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
        NSApplication.shared.postEvent(
          try event(kind, at: place, holding: keys, count: count), atStart: false)
      }
    }
  }

  /// `event(_:at:holding:count:)` is one half of a click.
  ///
  /// - Parameters:
  ///   - kind: `NSEvent.EventType`. What happens with the button.
  ///   - place: `CGPoint`. The place in the window.
  ///   - keys: `NSEvent.ModifierFlags`. The keys that are held down.
  ///   - count: `Int`. Which click of several this is.
  /// - Returns: `NSEvent`. As it would come from a real mouse.
  /// - Throws: `ExpectationFailedError` if macOS cannot make it.
  private func event(
    _ kind: NSEvent.EventType, at place: CGPoint, holding keys: NSEvent.ModifierFlags = [],
    count: Int = 1
  ) throws -> NSEvent {
    try #require(
      NSEvent.mouseEvent(
        with: kind, location: place, modifierFlags: keys,
        timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
        context: nil, eventNumber: 0, clickCount: count, pressure: 1))
  }
}

extension NSWindow {
  /// `list` is the list of recordings.
  ///
  /// `NSOutlineView?`. SwiftUI makes its lists with it. `nil` if there is no recording.
  var list: NSOutlineView? { lists.first }

  /// `lists` are all lists at the side.
  ///
  /// `[NSOutlineView]`. The recordings first, and the library last.
  var lists: [NSOutlineView] { contentView.map(lists) ?? [] }

  /// `playbackButtons` are the buttons below the video.
  ///
  /// `[NSButton]`. From left to right. The last one opens the menu with speeds.
  var playbackButtons: [NSButton] {
    let side = list.map { $0.convert($0.bounds, to: nil).maxX } ?? 0
    let project = unsafe windowController?.document as? ProjectDocument
    let isTimelineShown = project?.workspace.timeline.isShown == true
    let foot = isTimelineShown ? TimelinePicture.height + 8 : 0
    return (contentView.map(buttons) ?? [])
      .filter { (foot..<foot + 34).contains($0.convert($0.bounds, to: nil).maxY) }
      .filter { $0.convert($0.bounds, to: nil).minX > side }
      .sorted { $0.convert($0.bounds, to: nil).minX < $1.convert($1.bounds, to: nil).minX }
  }

  /// `buttons(in:)` looks for buttons.
  ///
  /// - Parameter view: `NSView`. Where to look.
  /// - Returns: `[NSButton]`. All of them.
  private func buttons(in view: NSView) -> [NSButton] {
    (view as? NSButton).map { [$0] } ?? view.subviews.flatMap(buttons)
  }

  /// `lists(in:)` finds all lists in a view.
  ///
  /// - Parameter view: `NSView`. The view to look through, with everything inside.
  /// - Returns: `[NSOutlineView]`. From top to bottom.
  private func lists(in view: NSView) -> [NSOutlineView] {
    (view as? NSOutlineView).map { [$0] } ?? view.subviews.flatMap(lists)
  }
}
