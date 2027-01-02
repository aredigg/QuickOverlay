// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import AppKit
import OverlayInterface
import OverlayModel

/// The commands for the timeline in the menu "View".
extension ProjectDocument {
  /// `showTimeline(_:)` shows or hides the timeline below the video.
  ///
  /// - Parameter sender: `Any?`. The menu item.
  @objc func showTimeline(_ sender: Any?) { workspace.timeline.isShown.toggle() }

  /// `zoomIn(_:)` shows less time on the timeline.
  ///
  /// - Parameter sender: `Any?`. The menu item.
  @objc func zoomIn(_ sender: Any?) { workspace.timeline.zoomIn() }

  /// `zoomOut(_:)` shows more time on the timeline.
  ///
  /// - Parameter sender: `Any?`. The menu item.
  @objc func zoomOut(_ sender: Any?) { workspace.timeline.zoomOut() }

  /// `showWholeRecording(_:)` shows all of the recording on the timeline.
  ///
  /// - Parameter sender: `Any?`. The menu item.
  @objc func showWholeRecording(_ sender: Any?) { workspace.timeline.showAll() }

  /// `canShowTimeline(with:)` tells in the menu what the command for the timeline does now.
  ///
  /// - Parameter item: `NSMenuItem?`. The menu item.
  /// - Returns: `Bool`. `false` if there is no video, because then there is no timeline either.
  func canShowTimeline(with item: NSMenuItem?) -> Bool {
    item?.title = String(localized: workspace.timeline.isShown ? .hideTimeline : .showTimeline)
    return !workspace.project.snapshot.clips.isEmpty
  }
}
