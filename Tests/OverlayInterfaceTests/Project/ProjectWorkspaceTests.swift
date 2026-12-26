// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import MovieContainer
import Observation
import OverlayModel
import TestSupport
import Testing

@testable import OverlayInterface

/// `ProjectWorkspaceTests` guards what happens between the buttons of a window and its project.
@Suite(.timeLimit(.minutes(1))) @MainActor struct ProjectWorkspaceTests {
  /// `thePanelServesTwoPurposes()` fails if the video that the user chooses for a missing one is
  /// added at the end, or if videos cannot be added any more after that.
  ///
  /// The panel is closed before it tells what was chosen. While it is open, the keys of the menu
  /// bar still work, and must not change what it is for.
  @Test func thePanelServesTwoPurposes() async throws {
    try await TemporaryFolder.use { folder in
      let places = ["a.mp4", "b.mp4"].map { folder.appending(path: $0) }
      for (place, width) in zip(places, [UInt16(1920), 1280]) {
        var video = TestVideo()
        video.add([[1]], lasting: 1000, as: .pictures(width: width, height: 720))
        try Data(video.bytes).write(to: place)
      }
      let missing = MediaReference(
        folder.appending(path: "c.mp4"), bookmark: nil,
        identity: MovieIdentity(size: 1, fingerprint: Data()))
      let project = OverlayProject()
      project.change("Add") { $0.clips = [ProjectClip(missing)] }
      let workspace = ProjectWorkspace(project)
      workspace.chooseVideos(for: missing)
      workspace.chooseVideos()
      #expect(workspace.isChoosingVideos)
      workspace.isChoosingVideos = false
      workspace.use([places[0]])
      await finish(workspace)
      #expect(project.snapshot.clips.map(\.name) == ["a"])
      workspace.chooseVideos()
      workspace.isChoosingVideos = false
      workspace.use([places[1]])
      await finish(workspace)
      #expect(project.snapshot.clips.map(\.name) == ["a", "b"])
    }
  }

  /// `finish(_:)` waits until nothing is being opened any more.
  ///
  /// - Parameter workspace: `ProjectWorkspace`. Opens files.
  private func finish(_ workspace: ProjectWorkspace) async {
    let states = Observations { workspace.media.progress == nil }
    for await isReady in states where isReady { return }
  }
}
