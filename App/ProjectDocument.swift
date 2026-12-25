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
/// looks like.
final class ProjectDocument: NSDocument {
  /// `makeWindowControllers()` creates the window.
  ///
  /// The first one opens where it was the last time, and as large. Each further one is as large as
  /// the one before it and a little lower, so that both can be seen.
  override func makeWindowControllers() {
    let content = NSHostingController(rootView: ProjectView())
    content.sizingOptions = .minSize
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
}
