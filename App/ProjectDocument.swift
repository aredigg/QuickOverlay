// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import AppKit
import OverlayInterface
import OverlayModel
import SwiftUI

/// `ProjectDocument` is a project that is open.
///
/// ## Purpose
///
/// macOS opens, saves, names and closes documents by itself. This tells it what is saved, what the
/// window of a project looks like, and what the commands in the menu bar do with the project.
///
/// Projects are written on another thread, because that happens all the time while the user works.
/// They are read on the main thread, which takes less than a millisecond for a usual one. Swift 6.4
/// does not allow AppKit to create documents on another thread.
///
/// The videos of a project are never documents themselves. macOS would otherwise save the project
/// into them.
final class ProjectDocument: NSDocument {
  /// `project` is what is saved.
  ///
  /// `OverlayProject`. Can be used on any thread.
  private nonisolated let project = OverlayProject()

  /// `workspace` is what the window shows.
  ///
  /// `ProjectWorkspace`. The project with its open videos.
  private(set) lazy var workspace = ProjectWorkspace(project)

  /// `autosavesInPlace` tells macOS to save every change by itself.
  ///
  /// `Bool`. Always `true`. macOS then also keeps earlier versions of the project.
  override nonisolated static var autosavesInPlace: Bool { true }

  /// `canAsynchronouslyWrite(to:ofType:for:)` tells macOS to save projects in the background.
  ///
  /// - Parameters:
  ///   - url: `URL`. Where the project will be.
  ///   - typeName: `String`. The type of the project.
  ///   - saveOperation: `NSDocument.SaveOperationType`. Whether the user or macOS wants it.
  /// - Returns: `Bool`. Always `true`.
  override func canAsynchronouslyWrite(
    to url: URL, ofType typeName: String, for saveOperation: NSDocument.SaveOperationType
  ) -> Bool { true }

  /// `isDragging` tells whether the user is moving something with the mouse.
  ///
  /// `() -> Bool`. Asks macOS whether a button is held down. Tests pretend that one is.
  var isDragging: () -> Bool = { NSEvent.pressedMouseButtons != 0 }

  /// `autosave(withImplicitCancellability:completionHandler:)` saves without being asked, but not
  /// while the user drags something.
  ///
  /// At the end of every save, macOS holds up the window for 0.1 s, because it tells Spotlight
  /// about the file. This can be seen when something follows the mouse. macOS does not try again by
  /// itself, so this asks for it.
  ///
  /// - Parameters:
  ///   - isCancellable: `Bool`. `false` if it must happen now, for example before the app ends.
  ///   - completionHandler: `((any Error)?) -> Void`. Told when it is done, or that it was put off.
  override func autosave(
    withImplicitCancellability isCancellable: Bool,
    completionHandler: @escaping ((any Error)?) -> Void
  ) {
    guard isCancellable, isDragging() else {
      super.autosave(
        withImplicitCancellability: isCancellable, completionHandler: completionHandler)
      return
    }
    completionHandler(CocoaError(.userCancelled))
    scheduleAutosaving()
  }

  /// `read(from:ofType:)` opens a project that was saved.
  ///
  /// - Parameters:
  ///   - fileWrapper: `FileWrapper`. What is on the disk.
  ///   - typeName: `String`. The type of the project.
  /// - Throws: `ProjectFileError`. macOS shows it to the user.
  override nonisolated func read(from fileWrapper: FileWrapper, ofType typeName: String) throws {
    project.restore(try ProjectFile(fileWrapper).project)
  }

  /// `fileWrapper(ofType:)` gives macOS what it saves.
  ///
  /// The interface waits until the present state is copied, which takes no noticeable time.
  ///
  /// - Parameter typeName: `String`. The type of the project.
  /// - Returns: `FileWrapper`. What will be on the disk.
  /// - Throws: `ProjectFileError`. macOS shows it to the user.
  override nonisolated func fileWrapper(ofType typeName: String) throws -> FileWrapper {
    let file = ProjectFile(project.snapshot)
    unblockUserInteraction()
    return try file.package()
  }

  /// `revert(toContentsOf:ofType:)` goes back to an earlier version.
  ///
  /// - Parameters:
  ///   - url: `URL`. Where the earlier version is.
  ///   - typeName: `String`. The type of the project.
  /// - Throws: `ProjectFileError`. macOS shows it to the user.
  override func revert(toContentsOf url: URL, ofType typeName: String) throws {
    try super.revert(toContentsOf: url, ofType: typeName)
    workspace.media.open()
  }

  /// `makeWindowControllers()` creates the window, and opens the videos.
  ///
  /// The first one opens where it was the last time, and as large. Each further one is as large as
  /// the one before it and a little lower, so that both can be seen. A saved project takes the
  /// place of an empty one, such as the one that opens with the app.
  ///
  /// The list of videos reaches up to the top edge, as in other apps for the Mac.
  override func makeWindowControllers() {
    undoManager = project.undoManager
    project.noteRelocation = { [weak self] in self?.updateChangeCount(.changeDiscardable) }
    workspace.media.open()
    let content = NSHostingController(rootView: ProjectView(workspace))
    content.sizingOptions = .minSize
    content.sceneBridgingOptions = .toolbars
    let window = NSWindow(contentViewController: content)
    window.styleMask.insert(.fullSizeContentView)
    window.setContentSize(NSSize(width: 1200, height: 760))
    window.center()
    let others = NSDocumentController.shared.documents
      .compactMap { $0 as? ProjectDocument }.filter { $0.windowForSheet != nil }
    let empty = fileURL == nil ? nil : others.last(where: \.isUntouched)
    let neighbor = empty?.windowForSheet ?? others.last?.windowForSheet
    empty?.close()
    let controller = NSWindowController(window: window)
    controller.windowFrameAutosaveName = "projectWindow"
    if let neighbor {
      window.setFrame(neighbor.frame, display: false)
      if empty == nil {
        window.cascadeTopLeft(from: neighbor.cascadeTopLeft(from: .zero))
      }
    }
    controller.shouldCloseDocument = true
    addWindowController(controller)
  }

  /// `windowForSheet` is the window in which macOS asks something about the project.
  ///
  /// `NSWindow?`. Never the one that only shows the video. `nil` before there is a window.
  override var windowForSheet: NSWindow? {
    windowControllers.first { !($0 is VideoWindow) }?.window
  }

  /// `close()` ends the work with the project.
  ///
  /// macOS can hold on to the window until the next click. The video does not wait for that.
  override func close() {
    workspace.preview.close()
    super.close()
  }

  /// `canClose(withDelegate:shouldClose:contextInfo:)` saves the places in the videos before the
  /// project is closed.
  ///
  /// - Parameters:
  ///   - delegate: `Any`. Waits for the answer.
  ///   - shouldCloseSelector: `Selector?`. What it is told.
  ///   - contextInfo: `UnsafeMutableRawPointer?`. Something of its own, which it gets back.
  override func canClose(
    withDelegate delegate: Any, shouldClose shouldCloseSelector: Selector?,
    contextInfo: UnsafeMutableRawPointer?
  ) {
    savePlaces {
      unsafe super.canClose(
        withDelegate: delegate, shouldClose: shouldCloseSelector, contextInfo: contextInfo)
    }
  }

  /// `savePlaces(_:)` saves where the user was in each video, if this has changed.
  ///
  /// Watching a video is no reason to save the project all the time, because macOS holds up the
  /// window for a moment after that. If the place cannot be saved, for example because the project
  /// is locked, nobody is asked what to do. It is not important enough.
  ///
  /// - Parameter completion: `() -> Void`. Called when this is finished, also if it did not work.
  func savePlaces(_ completion: @escaping () -> Void) {
    workspace.notePlace()
    let target =
      fileURL.map { ($0, SaveOperationType.autosaveInPlaceOperation) }
      ?? autosavedContentsFileURL.map { ($0, .autosaveElsewhereOperation) }
    guard project.hasNewPlaces, let (place, operation) = target, let fileType else {
      completion()
      return
    }
    save(to: place, ofType: fileType, for: operation) { _ in completion() }
  }

  /// `isUntouched` tells whether nothing has happened in this project since it was created.
  ///
  /// `Bool`. `false` if something could be undone or done again.
  private var isUntouched: Bool {
    fileURL == nil && workspace.isUnused && !project.undoManager.canUndo
      && !project.undoManager.canRedo
  }

  /// `addVideos(_:)` lets the user choose videos.
  ///
  /// - Parameter sender: `Any?`. The menu item.
  @objc func addVideos(_ sender: Any?) {
    workspace.chooseVideos()
  }

  /// `locateVideos(_:)` lets the user show where the missing videos are.
  ///
  /// The panel names the first one. If the user shows a folder, all of them are looked for in it.
  ///
  /// - Parameter sender: `Any?`. The menu item.
  @objc func locateVideos(_ sender: Any?) {
    workspace.chooseVideos(for: workspace.media.missingFiles.first)
  }

  /// `moveVideosUp(_:)` lets the selected recordings be played earlier.
  ///
  /// - Parameter sender: `Any?`. The menu item.
  @objc func moveVideosUp(_ sender: Any?) {
    workspace.selected.moveUp()
  }

  /// `moveVideosDown(_:)` lets the selected recordings be played later.
  ///
  /// - Parameter sender: `Any?`. The menu item.
  @objc func moveVideosDown(_ sender: Any?) {
    workspace.selected.moveDown()
  }

  /// `joinVideos(_:)` makes one recording of the selected ones.
  ///
  /// - Parameter sender: `Any?`. The menu item.
  @objc func joinVideos(_ sender: Any?) {
    workspace.selected.join()
  }

  /// `splitVideos(_:)` makes a recording of each file of the selected ones.
  ///
  /// - Parameter sender: `Any?`. The menu item.
  @objc func splitVideos(_ sender: Any?) {
    workspace.selected.split()
  }

  /// `showInformation(_:)` shows or hides the panel beside the video.
  ///
  /// - Parameter sender: `Any?`. The menu item.
  @objc func showInformation(_ sender: Any?) {
    workspace.switchInformation()
  }

  /// `showGuides(_:)` shows or hides the lines that help to place items.
  ///
  /// - Parameter sender: `Any?`. The menu item.
  @objc func showGuides(_ sender: Any?) {
    workspace.areGuidesShown.toggle()
  }

  /// `changePlacement(_:)` decides how items are placed from now on.
  ///
  /// Nothing moves because of it.
  ///
  /// - Parameter sender: `Any?`. The menu item. Holds the `PlacementMode`.
  @objc func changePlacement(_ sender: Any?) {
    guard let mode = (sender as? NSMenuItem)?.representedObject as? PlacementMode else { return }
    workspace.placement = mode
  }

  /// `canChangePlacement(with:)` ticks the way in which items are placed now.
  ///
  /// - Parameter item: `NSMenuItem?`. The menu item.
  /// - Returns: `Bool`. `false` if there is no video.
  private func canChangePlacement(with item: NSMenuItem?) -> Bool {
    item?.state = item?.representedObject as? PlacementMode == workspace.placement ? .on : .off
    return !workspace.project.snapshot.clips.isEmpty
  }

  /// `changeItems(_:)` does something with the selected items on the video.
  ///
  /// - Parameter sender: `Any?`. The menu item. Holds the `ItemCommand`.
  @objc func changeItems(_ sender: Any?) {
    guard let command = (sender as? NSMenuItem)?.representedObject as? ItemCommand else { return }
    workspace.selectedItems.perform(command)
  }

  /// `canChangeItems(with:)` tells whether a command for items would do something.
  ///
  /// - Parameter item: `NSMenuItem?`. The menu item.
  /// - Returns: `Bool`. `false` also if there is no video, because then there are no items to see.
  private func canChangeItems(with item: NSMenuItem?) -> Bool {
    guard let command = item?.representedObject as? ItemCommand else { return false }
    return !workspace.project.snapshot.clips.isEmpty && workspace.selectedItems.canPerform(command)
  }

  /// `canShowGuides(with:)` tells in the menu what the command for the lines does now.
  ///
  /// - Parameter item: `NSMenuItem?`. The menu item.
  /// - Returns: `Bool`. `false` if there is no video.
  private func canShowGuides(with item: NSMenuItem?) -> Bool {
    item?.title = String(localized: workspace.areGuidesShown ? .hideGuides : .showGuides)
    return !workspace.project.snapshot.clips.isEmpty
  }

  /// `canShowInformation(with:)` tells in the menu what the command for the panel does now.
  ///
  /// - Parameter item: `NSMenuItem?`. The menu item.
  /// - Returns: `Bool`. `false` if there is no video, because then there is no panel either.
  private func canShowInformation(with item: NSMenuItem?) -> Bool {
    item?.title = String(
      localized: workspace.isInformationShown ? .hideInformation : .showInformation)
    return !workspace.project.snapshot.clips.isEmpty
  }

  /// `validateUserInterfaceItem(_:)` dims commands that have nothing to do at the moment.
  ///
  /// - Parameter item: `any NSValidatedUserInterfaceItem`. The menu item.
  /// - Returns: `Bool`. Whether it can be used.
  override func validateUserInterfaceItem(_ item: any NSValidatedUserInterfaceItem) -> Bool {
    switch item.action {
    case #selector(locateVideos(_:)): !workspace.media.missingFiles.isEmpty
    case #selector(moveVideosUp(_:)): workspace.selected.canMoveUp
    case #selector(moveVideosDown(_:)): workspace.selected.canMoveDown
    case #selector(joinVideos(_:)): workspace.selected.canBeJoined
    case #selector(splitVideos(_:)): workspace.selected.canBeSplit
    case #selector(showInformation(_:)): canShowInformation(with: item as? NSMenuItem)
    case #selector(changePlacement(_:)): canChangePlacement(with: item as? NSMenuItem)
    case #selector(changeItems(_:)): canChangeItems(with: item as? NSMenuItem)
    case #selector(showGuides(_:)): canShowGuides(with: item as? NSMenuItem)
    case #selector(showVideoWindow(_:)), #selector(showVideoInFullScreen(_:)),
      #selector(hideVideo(_:)):
      canShowVideo(with: item as? NSMenuItem)
    case #selector(showTimeline(_:)): canShowTimeline(with: item as? NSMenuItem)
    case #selector(zoomIn(_:)): workspace.timeline.canZoomIn
    case #selector(zoomOut(_:)), #selector(showWholeRecording(_:)): workspace.timeline.canZoomOut
    case #selector(playOrPause(_:)), #selector(playForwards(_:)), #selector(playBackwards(_:)),
      #selector(stopPlaying(_:)), #selector(showPreviousFrame(_:)), #selector(showNextFrame(_:)),
      #selector(goToBeginning(_:)), #selector(goToEnd(_:)), #selector(changeSpeed(_:)),
      #selector(markStart(_:)), #selector(markEnd(_:)), #selector(clearMarks(_:)),
      #selector(switchLoop(_:)):
      canPlay(with: item as? NSMenuItem)
    default: super.validateUserInterfaceItem(item)
    }
  }
}
