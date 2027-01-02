// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import MediaPipeline
import OverlayFoundation
import OverlayModel
import OverlayRendering
import SwiftUI
import Synchronization
import TestSupport
import Testing

@testable import OverlayInterface

/// `VideoViewTests` guards that the window of the video shows the same as that of the project.
@Suite(.timeLimit(.minutes(1)), .serialized, .enabled(if: TestWindow.isAwake))
@MainActor struct VideoViewTests {
  /// `bothWindowsShowTheSame()` fails if an item or a recording is only seen in one of the windows,
  /// if the video stands still because the window of the project cannot be seen, or if something is
  /// drawn for a window that is closed.
  ///
  /// - Throws: `any Error`. If this Mac cannot write or play the films.
  @Test func bothWindowsShowTheSame() async throws {
    let stage = try await PreviewStage([60, 120], left: 260)
    let (workspace, preview) = (stage.workspace, stage.workspace.preview)
    await preview.show(stage.clips[0])
    #expect(preview.visible?.screens.second == nil)
    preview.isVideoHidden = true
    #expect(preview.visible?.screen.isVideoHidden == true)
    preview.isSeenTwice = true
    let window = TestWindow(with: NSHostingView(rootView: VideoView(workspace)), left: 280)
    defer { window.close() }
    for clip in stage.clips {
      await preview.show(clip)
      let screens = try #require(preview.visible?.screens)
      let second = try #require(screens.second)
      let typesetter = Typesetter()
      let lists = {
        [screens.main, second].map {
          $0.overlay?.list(at: VideoTime(nanoseconds: 0), with: typesetter)
        }
      }
      #expect(lists()[0] != nil && lists()[0] == lists()[1])
      #expect(screens.main.isVideoHidden && second.isVideoHidden)
      while second.state != .showing { try await Task.sleep(for: .milliseconds(1)) }
      let old = lists()[0]
      workspace.project.change("Add") { $0.items.append(contentsOf: $0.items.prefix(1)) }
      while lists()[0] == old { try await Task.sleep(for: .milliseconds(1)) }
      while lists()[0] != lists()[1] { try await Task.sleep(for: .milliseconds(1)) }
    }
    stage.hide()
    workspace.playback.play(at: 1)
    let times = Observations { workspace.playback.time }
    var seen = Set<VideoTime>()
    for await time in times {
      seen.insert(time)
      if time == workspace.playback.lastTime { break }
    }
    #expect(seen.count > 5, "\(seen.count)")
    preview.isSeenTwice = false
    #expect(preview.visible?.screens.second == nil)
  }
}
