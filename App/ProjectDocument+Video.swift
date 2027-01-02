// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import AppKit
import OverlayInterface
import OverlayModel

/// The video can have a window of its own, or be hidden.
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

  /// `hideVideo(_:)` shows the items alone, or on the video again.
  ///
  /// - Parameter sender: `Any?`. The menu item.
  @objc func hideVideo(_ sender: Any?) { workspace.preview.isVideoHidden.toggle() }

  /// `makeVideoWindow()` creates the window.
  ///
  /// - Returns: `VideoWindow`. It belongs to the project, and is closed with it.
  private func makeVideoWindow() -> VideoWindow {
    let video = VideoWindow(for: workspace, beside: windowForSheet)
    addWindowController(video)
    return video
  }

  /// `canShowVideo(with:)` tells in the menu what the commands for the video do now.
  ///
  /// - Parameter item: `NSMenuItem?`. The menu item.
  /// - Returns: `Bool`. `false` if there is no video. The window can always be closed.
  func canShowVideo(with item: NSMenuItem?) -> Bool {
    let isOpen = videoWindow != nil
    let title: LocalizedStringResource =
      switch item?.action {
      case #selector(hideVideo(_:)): workspace.preview.isVideoHidden ? .showVideo : .onlyItems
      case #selector(showVideoWindow(_:)): isOpen ? .closeVideoWindow : .openVideoWindow
      default: videoWindow?.isFull == true ? .leaveVideoFullScreen : .videoFullScreen
      }
    item?.title = String(localized: title)
    return isOpen || !workspace.project.snapshot.clips.isEmpty
  }
}
