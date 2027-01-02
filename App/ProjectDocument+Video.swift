// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import AppKit
import OverlayInterface
import OverlayModel

/// The video can also have a window of its own.
extension ProjectDocument {
  /// `videoWindow` is the window that only shows the video.
  ///
  /// `VideoWindow?`. `nil` while it is closed.
  var videoWindow: VideoWindow? { windowControllers.lazy.compactMap { $0 as? VideoWindow }.first }

  /// `showVideoWindow(_:)` opens or closes the window that only shows the video.
  ///
  /// - Parameter sender: `Any?`. The menu item.
  @objc func showVideoWindow(_ sender: Any?) {
    if let videoWindow { videoWindow.close() } else { makeVideoWindow().open(isFull: false) }
  }

  /// `showVideoInFullScreen(_:)` lets the video fill the display, or ends this.
  ///
  /// If the video has a window already, this happens on the display where the window is.
  ///
  /// - Parameter sender: `Any?`. The menu item.
  @objc func showVideoInFullScreen(_ sender: Any?) {
    if let videoWindow, videoWindow.isFull {
      videoWindow.leaveFullScreen()
    } else {
      (videoWindow ?? makeVideoWindow()).open(isFull: true)
    }
  }

  /// `makeVideoWindow()` creates the window.
  ///
  /// - Returns: `VideoWindow`. It belongs to the project, and is closed with it.
  private func makeVideoWindow() -> VideoWindow {
    let video = VideoWindow(for: workspace, beside: windowForSheet)
    addWindowController(video)
    return video
  }

  /// `canShowVideo(with:)` tells in the menu what the commands for this window do now.
  ///
  /// - Parameter item: `NSMenuItem?`. The menu item.
  /// - Returns: `Bool`. `false` if there is no video. The window can always be closed.
  func canShowVideo(with item: NSMenuItem?) -> Bool {
    let isOpen = videoWindow != nil
    if item?.action == #selector(showVideoWindow(_:)) {
      item?.title = String(localized: isOpen ? .closeVideoWindow : .openVideoWindow)
    } else {
      let isFull = videoWindow?.isFull == true
      item?.title = String(localized: isFull ? .leaveVideoFullScreen : .videoFullScreen)
    }
    return isOpen || !workspace.project.snapshot.clips.isEmpty
  }
}
