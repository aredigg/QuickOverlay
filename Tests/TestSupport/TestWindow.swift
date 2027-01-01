// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

public import AppKit

/// `TestWindow` is a window that can really be seen.
///
/// ## Purpose
///
/// macOS only asks for the pictures of a video if somebody could see them. This window is always in
/// front, even of an app that fills the whole display, but it is hardly larger than a dot. It lets
/// all clicks through, and does not take the place of the window in which somebody works.
@MainActor public final class TestWindow {
  /// `isAwake` tells if windows can be seen now.
  ///
  /// `Bool`. `false` if the display is asleep, or if the Mac is locked.
  public nonisolated static var isAwake: Bool {
    let session = CGSessionCopyCurrentDictionary() as? [String: Any]
    let isLocked = session?["CGSSessionScreenIsLocked"] as? Bool ?? false
    return CGDisplayIsAsleep(CGMainDisplayID()) == 0 && !isLocked
  }

  /// `isMirrored` tells if another display shows the same.
  ///
  /// `Bool`. If the display is sent to a television with AirPlay, macOS does not tell when a
  /// picture was seen.
  public nonisolated static var isMirrored: Bool {
    CGDisplayIsInMirrorSet(CGMainDisplayID()) != 0
  }

  /// `window` is the window itself.
  ///
  /// `NSWindow`. It has 16 × 9 points.
  private let window: NSWindow

  /// `init(with:left:)` opens the window.
  ///
  /// - Parameters:
  ///   - content: `NSView`. Fills the window.
  ///   - left: `Double`. How far the window is from the edge of the display. If one window covers
  ///     another, macOS hardly asks for pictures. So each test has its own place.
  public init(with content: NSView, left: Double) {
    NSApplication.shared.setActivationPolicy(.accessory)
    let place = CGRect(x: left, y: 0, width: 16, height: 9)
    window = NSWindow(
      contentRect: place, styleMask: [.borderless], backing: .buffered, defer: false)
    window.isReleasedWhenClosed = false
    window.ignoresMouseEvents = true
    window.level = .screenSaver
    window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
    window.contentView = content
    window.orderFrontRegardless()
    CATransaction.flush()
  }

  /// `init(with:left:)` opens a window for a single layer.
  ///
  /// - Parameters:
  ///   - layer: `CALayer`. Fills the window.
  ///   - left: `Double`. How far the window is from the edge of the display.
  public convenience init(with layer: CALayer, left: Double) {
    let view = NSView(frame: CGRect(x: 0, y: 0, width: 16, height: 9))
    view.wantsLayer = true
    view.layer?.addSublayer(layer)
    layer.frame = view.bounds
    self.init(with: view, left: left)
  }

  /// `hide()` lets nobody see the window any more, although it is still open.
  public func hide() {
    window.orderOut(nil)
  }

  /// `close()` takes the window from the display.
  public func close() {
    window.close()
  }
}
