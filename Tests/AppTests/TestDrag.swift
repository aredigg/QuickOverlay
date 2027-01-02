// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import AppKit
import Testing

/// `TestDrag` is something that is dragged, without anybody holding the mouse.
///
/// ## Purpose
///
/// macOS tells a window about a drag through such an object. A test can therefore drop files in the
/// same way as the Finder does, and move rows in the same way as the user.
@MainActor final class TestDrag: NSObject, NSDraggingInfo {
  /// `window` is the window below the mouse.
  ///
  /// `NSWindow`. It gets what is dragged.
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
    draggingLocation = CGPoint(x: window.frame.width / 2, y: window.frame.height / 2)
    draggingSource = nil
    draggingSourceOperationMask = [.copy, .link, .generic]
    super.init()
    draggingPasteboard.writeObjects(places.map { $0 as NSURL })
  }

  /// `init(libraryRow:to:in:)` begins to drag an item of the library.
  ///
  /// SwiftUI also offers it as a file. macOS only hands over such a file during a real drag, so
  /// this one only has the item itself.
  ///
  /// - Parameters:
  ///   - row: `Int`. Where it is, counted from zero. The titles are rows too.
  ///   - place: `CGPoint`. Where the mouse is, from the bottom left corner of the window.
  ///   - window: `NSWindow`. The window with the library.
  /// - Throws: `ExpectationFailedError` if there is no such row, or if it cannot be dragged.
  init(libraryRow row: Int, to place: CGPoint, in window: NSWindow) throws {
    let list = try #require(window.lists.last)
    let item = try #require(list.item(atRow: row))
    let content = try #require(list.dataSource?.outlineView?(list, pasteboardWriterForItem: item))
    self.window = window
    draggingLocation = place
    draggingSource = list
    draggingSourceOperationMask = .copy
    super.init()
    let source = NSPasteboard.withUniqueName()
    defer { source.releaseGlobally() }
    source.writeObjects([content])
    let type = NSPasteboard.PasteboardType("com.jackalworks.quickoverlay.item")
    let data = try #require(source.data(forType: type))
    draggingPasteboard.setData(data, forType: type)
  }

  /// `init(row:to:in:)` begins to drag a recording to another place in the list.
  ///
  /// - Parameters:
  ///   - row: `Int`. Where it is, counted from zero.
  ///   - target: `Int`. The row before which it will be. For the end, it is the number of rows.
  ///   - window: `NSWindow`. The window with the list.
  /// - Throws: `ExpectationFailedError` if there is no list, or if the row cannot be dragged.
  init(row: Int, to target: Int, in window: NSWindow) throws {
    let list = try #require(window.list)
    let item = try #require(list.item(atRow: row))
    let content = try #require(list.dataSource?.outlineView?(list, pasteboardWriterForItem: item))
    let last = list.rect(ofRow: list.numberOfRows - 1)
    let edge = target < list.numberOfRows ? list.rect(ofRow: target).minY + 1 : last.maxY - 1
    self.window = window
    draggingLocation = list.convert(CGPoint(x: last.midX, y: edge), to: nil)
    draggingSource = list
    draggingSourceOperationMask = .move
    super.init()
    draggingPasteboard.writeObjects([content])
    list.dataSource?.outlineView?(
      list, draggingSession: NSDraggingSession(), willBeginAt: draggingLocation, forItems: [item])
  }

  /// `drop()` lets go what is dragged.
  ///
  /// - Returns: `Bool`. Whether the window has taken it.
  func drop() -> Bool {
    defer { draggingPasteboard.releaseGlobally() }
    guard let target = window.contentView.flatMap(target),
      !target.draggingEntered(self).isEmpty, target.prepareForDragOperation(self),
      target.performDragOperation(self)
    else { return false }
    target.concludeDragOperation(self)
    return true
  }

  /// `target(in:)` finds the view that takes what is dragged.
  ///
  /// It is chosen as macOS does it: the innermost view at the front that is below the mouse and
  /// wants something of this kind.
  ///
  /// - Parameter view: `NSView`. The view to look through, with everything inside.
  /// - Returns: `NSView?`. `nil` if nothing can be dropped here.
  private func target(in view: NSView) -> NSView? {
    guard !view.isHidden, view.bounds.contains(view.convert(draggingLocation, from: nil)) else {
      return nil
    }
    if let inner = view.subviews.reversed().lazy.compactMap(target).first { return inner }
    return draggingPasteboard.availableType(from: view.registeredDraggedTypes).map { _ in view }
  }

  /// `draggingDestinationWindow` is the window below the mouse.
  ///
  /// `NSWindow?`. Never `nil`.
  var draggingDestinationWindow: NSWindow? { window }

  /// `draggingLocation` is where the mouse is.
  ///
  /// `NSPoint`. For files, the middle of the window.
  let draggingLocation: NSPoint

  /// `draggedImageLocation` is where the picture of what is dragged is.
  ///
  /// `NSPoint`. The same place as that of the mouse.
  var draggedImageLocation: NSPoint { draggingLocation }

  /// `draggedImage` is the picture of what is dragged.
  ///
  /// `NSImage?`. Always `nil`, because nobody sees it.
  var draggedImage: NSImage? { nil }

  /// `draggingSource` is the object that began the drag.
  ///
  /// `Any?`. The list for a row. `nil` for files, as for every drag from another app.
  let draggingSource: Any?

  /// `draggingSequenceNumber` stands for this drag.
  ///
  /// `Int`. The same as long as it lasts.
  let draggingSequenceNumber = 1

  /// `draggingSourceOperationMask` tells what may happen with it.
  ///
  /// `NSDragOperation`. For files, the same as in the Finder. Rows can only be moved.
  let draggingSourceOperationMask: NSDragOperation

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
