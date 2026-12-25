// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import AppKit

/// `TestDrag` is a drag from another app, without anybody holding the mouse.
///
/// ## Purpose
///
/// macOS tells a window about a drag through such an object. A test can therefore drop files in the
/// same way as the Finder does.
@MainActor final class TestDrag: NSObject, NSDraggingInfo {
  /// `window` is the window below the mouse.
  ///
  /// `NSWindow`. It gets the files.
  private let window: NSWindow

  /// `draggingPasteboard` holds what is dragged.
  ///
  /// `NSPasteboard`. Only for this drag. What the user has copied stays as it is.
  let draggingPasteboard = NSPasteboard.withUniqueName()

  /// `init(_:over:)` begins to drag files.
  ///
  /// - Parameters:
  ///   - places: `[URL]`. The files and folders.
  ///   - window: `NSWindow`. The window below the mouse.
  init(_ places: [URL], over window: NSWindow) {
    self.window = window
    super.init()
    draggingPasteboard.writeObjects(places.map { $0 as NSURL })
  }

  /// `drop()` holds the files over the middle of the window, and lets them go.
  ///
  /// - Returns: `Bool`. Whether the window has taken them.
  func drop() -> Bool {
    defer { draggingPasteboard.releaseGlobally() }
    guard let target = window.contentView.flatMap(target),
      !target.draggingEntered(self).isEmpty, target.prepareForDragOperation(self),
      target.performDragOperation(self)
    else { return false }
    target.concludeDragOperation(self)
    return true
  }

  /// `target(in:)` finds the view that takes files.
  ///
  /// - Parameter view: `NSView`. The view to look through, with everything inside.
  /// - Returns: `NSView?`. `nil` if nothing can be dropped here.
  private func target(in view: NSView) -> NSView? {
    guard view.registeredDraggedTypes.isEmpty else { return view }
    return view.subviews.lazy.compactMap(target).first
  }

  /// `draggingDestinationWindow` is the window below the mouse.
  ///
  /// `NSWindow?`. Never `nil`.
  var draggingDestinationWindow: NSWindow? { window }

  /// `draggingLocation` is where the mouse is.
  ///
  /// `NSPoint`. The middle of the window.
  var draggingLocation: NSPoint { NSPoint(x: window.frame.width / 2, y: window.frame.height / 2) }

  /// `draggedImageLocation` is where the picture of the files is.
  ///
  /// `NSPoint`. The same place as that of the mouse.
  var draggedImageLocation: NSPoint { draggingLocation }

  /// `draggedImage` is the picture of the files.
  ///
  /// `NSImage?`. Always `nil`, because nobody sees it.
  var draggedImage: NSImage? { nil }

  /// `draggingSource` is the object that began the drag.
  ///
  /// `Any?`. `nil`, as for every drag from another app.
  var draggingSource: Any? { nil }

  /// `draggingSequenceNumber` stands for this drag.
  ///
  /// `Int`. The same as long as it lasts.
  let draggingSequenceNumber = 1

  /// `draggingSourceOperationMask` tells what the other app allows.
  ///
  /// `NSDragOperation`. The same as the Finder.
  let draggingSourceOperationMask: NSDragOperation = [.copy, .link, .generic]

  /// `draggingFormation` tells how several files are arranged below the mouse.
  ///
  /// `NSDraggingFormation`. The window may change it.
  var draggingFormation: NSDraggingFormation = .default

  /// `animatesToDestination` tells whether the picture flies to its place.
  ///
  /// `Bool`. The window may change it.
  var animatesToDestination = false

  /// `numberOfValidItemsForDrop` tells how many files can be dropped.
  ///
  /// `Int`. The window may change it.
  var numberOfValidItemsForDrop = 0

  /// `springLoadingHighlight` tells how a button looks that opens when files are held over it.
  ///
  /// `NSSpringLoadingHighlight`. There is no such button.
  let springLoadingHighlight: NSSpringLoadingHighlight = .none

  /// `slideDraggedImage(to:)` would move the picture of the files.
  ///
  /// - Parameter screenPoint: `NSPoint`. Where to.
  func slideDraggedImage(to screenPoint: NSPoint) {}

  /// `resetSpringLoading()` would let a button open again.
  func resetSpringLoading() {}

  /// `enumerateDraggingItems(options:for:classes:searchOptions:using:)` would let the window change
  /// the picture of each file.
  ///
  /// - Parameters:
  ///   - options: `NSDraggingItemEnumerationOptions`. How to go through the files.
  ///   - view: `NSView?`. Whose places are used.
  ///   - classes: `[AnyClass]`. What to look for.
  ///   - searchOptions: `[NSPasteboard.ReadingOptionKey: Any]`. What else to respect.
  ///   - block: `(NSDraggingItem, Int, UnsafeMutablePointer<ObjCBool>) -> Void`. Would get each
  ///     file.
  func enumerateDraggingItems(
    options: NSDraggingItemEnumerationOptions, for view: NSView?, classes: [AnyClass],
    searchOptions: [NSPasteboard.ReadingOptionKey: Any],
    using block: (NSDraggingItem, Int, UnsafeMutablePointer<ObjCBool>) -> Void
  ) {}
}
