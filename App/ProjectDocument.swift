// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import AppKit
import OverlayInterface
import SwiftUI

/// `ProjectDocument` is a project that is open.
///
/// ## Purpose
///
/// macOS opens, names and closes documents by itself. This tells it what the window of a project
/// looks like, and what the commands in the menu bar do with the project.
///
/// The videos of a project are never documents themselves. macOS would otherwise save the project
/// into them.
final class ProjectDocument: NSDocument {
  /// `workspace` is what the window shows.
  ///
  /// `ProjectWorkspace`. Its changes can be undone with the commands of the document.
  private(set) lazy var workspace = ProjectWorkspace(undoManager: undoManager)

  /// `makeWindowControllers()` creates the window.
  ///
  /// The first one opens where it was the last time, and as large. Each further one is as large as
  /// the one before it and a little lower, so that both can be seen.
  override func makeWindowControllers() {
    let content = NSHostingController(rootView: ProjectView(workspace))
    content.sizingOptions = .minSize
    content.sceneBridgingOptions = .toolbars
    let window = NSWindow(contentViewController: content)
    window.setContentSize(NSSize(width: 1200, height: 760))
    window.center()
    let controller = NSWindowController(window: window)
    controller.windowFrameAutosaveName = "projectWindow"
    let others = NSDocumentController.shared.documents.compactMap(\.windowForSheet)
    if let neighbor = others.last {
      window.setFrame(neighbor.frame, display: false)
      window.cascadeTopLeft(from: neighbor.cascadeTopLeft(from: .zero))
    }
    addWindowController(controller)
  }

  /// `addVideos(_:)` lets the user choose videos.
  ///
  /// - Parameter sender: `Any?`. The menu item.
  @objc func addVideos(_ sender: Any?) {
    workspace.isChoosingVideos = true
  }
}
