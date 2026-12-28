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
    let folder = try TemporaryFolder()
    let places = ["a.mp4", "b.mp4"].map { folder.place.appending(path: $0) }
    for (place, width) in zip(places, [UInt16(1920), 1280]) {
      var video = TestVideo()
      video.add([[1]], lasting: 1000, as: .pictures(width: width, height: 720))
      try Data(video.bytes).write(to: place)
    }
    let missing = MediaReference(
      folder.place.appending(path: "c.mp4"), bookmark: nil,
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

  /// `theChosenRecordingIsSeen()` fails if the user selects a recording and sees another one, or if
  /// the video changes without need.
  ///
  /// If several are selected, or none, the one that is seen already stays, if that is possible.
  @Test func theChosenRecordingIsSeen() {
    let project = OverlayProject()
    let workspace = ProjectWorkspace(project)
    #expect(workspace.shown == nil)
    let files = ["a", "b", "c"].map { name in
      MediaReference(
        URL(filePath: "/videos/\(name).mp4"), bookmark: nil,
        identity: MovieIdentity(size: 1, fingerprint: Data(name.utf8)))
    }
    project.change("Add") { $0.clips = files.map(ProjectClip.init) }
    let clips = project.snapshot.clips
    for (selection, expected) in [
      ([], "a"), ([1], "b"), ([1, 2], "b"), ([], "b"), ([0, 2], "a"), ([2], "c"), ([0, 1], "a"),
    ] as [([Int], String)] {
      workspace.selection = Set(selection.map { clips[$0].id })
      #expect(workspace.shown?.name == expected, "\(selection)")
      workspace.preview.clip = workspace.shown?.id
    }
    project.change("Remove") { $0.clips.removeFirst() }
    #expect(workspace.shown?.name == "b")
  }

  /// `aVideoIsOpenedAgainWhenItsFilesChange()` fails if a missing video is found and still not
  /// seen, or if the video stops for a moment without need.
  ///
  /// If the same file is opened once more, the old one cannot be read any more. So this counts too.
  @Test func aVideoIsOpenedAgainWhenItsFilesChange() async throws {
    let folder = try TemporaryFolder()
    let places = ["a.mp4", "b.mp4"].map { folder.place.appending(path: $0) }
    for (number, place) in places.enumerated() {
      var video = TestVideo()
      video.add([[1]], lasting: 1000 + UInt32(number), as: .pictures(width: 1920, height: 1080))
      try Data(video.bytes).write(to: place)
    }
    let project = OverlayProject()
    let workspace = ProjectWorkspace(project)
    var requests = [workspace.request]
    workspace.add([places[0]])
    await finish(workspace)
    requests.append(workspace.request)
    workspace.add([places[1]])
    await finish(workspace)
    let clips = project.snapshot.clips
    workspace.moveClips(at: RangeSet([1], within: clips), to: 0)
    workspace.preview.clip = clips[0].id
    #expect(workspace.request == requests.last)
    workspace.selection = Set(clips.map(\.id))
    #expect(workspace.request == requests.last)
    workspace.selected.join()
    requests.append(workspace.request)
    project.undoManager.undo()
    workspace.selection = [clips[1].id]
    requests.append(workspace.request)
    let reopened = ProjectWorkspace(project)
    for clip in clips {
      reopened.selection = [clip.id]
      requests.append(reopened.request)
    }
    for (number, request) in requests.enumerated() {
      #expect(!requests[..<number].contains(request), "\(number)")
    }
    reopened.media.open()
    await finish(reopened)
    #expect(reopened.request.isPossible && reopened.request.clip == workspace.request.clip)
    #expect(reopened.request != workspace.request)
  }

  /// `finish(_:)` waits until nothing is being opened any more.
  ///
  /// - Parameter workspace: `ProjectWorkspace`. Opens files.
  private func finish(_ workspace: ProjectWorkspace) async {
    let states = Observations { workspace.media.progress == nil }
    for await isReady in states where isReady { return }
  }
}
