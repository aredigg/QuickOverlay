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

/// `ClipSelectionTests` guards what the commands for the list do with the project.
@Suite(.timeLimit(.minutes(1))) @MainActor struct ClipSelectionTests {
  /// `videos()` writes some videos.
  ///
  /// - Returns: `TemporaryFolder`. "a", "b" and "c" are equally large, and "wide" is larger.
  /// - Throws: `any Error`. If a file cannot be written.
  private func videos() throws -> TemporaryFolder {
    let folder = try TemporaryFolder()
    for (number, name) in ["a", "b", "c", "wide"].enumerated() {
      var video = TestVideo()
      video.add(
        [[1]], lasting: 1000 + UInt32(number),
        as: .pictures(width: name == "wide" ? 3840 : 1920, height: 1080))
      try Data(video.bytes).write(to: folder.place.appending(path: name + ".mp4"))
    }
    return folder
  }

  /// `workspace(with:)` makes a project with all videos of a folder.
  ///
  /// - Parameter folder: `URL`. From ``videos()``.
  /// - Returns: `ProjectWorkspace`. At its end is "missing", which does not exist.
  private func workspace(with folder: URL) async -> ProjectWorkspace {
    let workspace = ProjectWorkspace(OverlayProject())
    workspace.add(["a", "b", "c", "wide"].map { folder.appending(path: $0 + ".mp4") })
    let states = Observations { workspace.media.progress == nil }
    for await isReady in states where isReady { break }
    let missing = MediaReference(
      folder.appending(path: "missing.mp4"), bookmark: nil,
      identity: MovieIdentity(size: 1, fingerprint: Data()))
    workspace.project.change("Add") { $0.clips.append(ProjectClip(missing)) }
    return workspace
  }

  /// `names(in:)` lists all recordings.
  ///
  /// - Parameter workspace: `ProjectWorkspace`. The workspace.
  /// - Returns: `[[String]]`. The names of the files of each one, without their endings.
  private func names(in workspace: ProjectWorkspace) -> [[String]] {
    workspace.project.snapshot.clips.map { clip in
      clip.files.map { $0.place.deletingPathExtension().lastPathComponent }
    }
  }

  /// `select(_:in:)` selects recordings.
  ///
  /// - Parameters:
  ///   - names: `[String]`. Their names.
  ///   - workspace: `ProjectWorkspace`. The workspace.
  /// - Returns: `ClipSelection`. What the menu bar works with then.
  private func select(_ names: [String], in workspace: ProjectWorkspace) -> ClipSelection {
    let clips = workspace.project.snapshot.clips.filter { names.contains($0.name) }
    workspace.selection = Set(clips.map(\.id))
    return workspace.selected
  }

  /// `theNextRecordingIsSeen()` fails if the video jumps to another place of the list when a
  /// recording is removed.
  ///
  /// Many people go through a list, and take out what they do not need.
  ///
  /// - Throws: `any Error`. If a file cannot be written.
  @Test func theNextRecordingIsSeen() async throws {
    let folder = try videos()
    let workspace = await workspace(with: folder.place)
    for (removed, seen) in [(["b"], "c"), (["wide", "missing"], "c"), (["c"], "a")] {
      let selected = select(removed, in: workspace)
      workspace.preview.clip = workspace.shown?.id
      selected.remove()
      #expect(workspace.shown?.name == seen, "\(removed)")
    }
    workspace.project.undoManager.undo()
    #expect(workspace.shown?.name == "c")
  }

  /// `onlyWhatFitsCanBeJoined()` fails if videos can be joined that no player could show one after
  /// the other, or that the app knows nothing about.
  ///
  /// A recording that is not in the project any more can still be selected.
  @Test func onlyWhatFitsCanBeJoined() async throws {
    let folder = try videos()
    let workspace = await workspace(with: folder.place)
    let fitting = [["a", "b"], ["c", "a", "b"]]
    let others = [[], ["a"], ["a", "wide"], ["a", "b", "wide"], ["a", "b", "missing"]]
    #expect(fitting.map { select($0, in: workspace).canBeJoined } == [true, true])
    #expect(others.map { select($0, in: workspace).canBeJoined } == others.map { _ in false })
    for names in others { select(names, in: workspace).join() }
    #expect(names(in: workspace) == [["a"], ["b"], ["c"], ["wide"], ["missing"]])
    _ = select(["a", "b"], in: workspace)
    workspace.project.change("Remove") { $0.clips.removeFirst() }
    #expect(!workspace.selected.canBeJoined)
  }

  /// `joiningAndSplittingGoTogether()` fails if the user has to select the videos again after
  /// changing their mind, or if one step does not bring everything back.
  @Test func joiningAndSplittingGoTogether() async throws {
    let folder = try videos()
    let workspace = await workspace(with: folder.place)
    let before = workspace.project.snapshot
    let undo = workspace.project.undoManager
    #expect(!select(["a", "c"], in: workspace).canBeSplit)
    workspace.selected.join()
    #expect(names(in: workspace) == [["a", "c"], ["b"], ["wide"], ["missing"]])
    #expect(undo.undoActionName == "Join Videos" && workspace.selected.canBeSplit)
    workspace.selected.split()
    #expect(names(in: workspace) == [["a"], ["c"], ["b"], ["wide"], ["missing"]])
    #expect(undo.undoActionName == "Split into Files" && workspace.selected.canBeJoined)
    undo.undo()
    undo.undo()
    #expect(workspace.project.snapshot == before)
  }

  /// `removingLeavesTheFilesAlone()` fails if a file is deleted from the disk, or if the menu does
  /// not tell what can be undone.
  @Test func removingLeavesTheFilesAlone() async throws {
    let folder = try videos()
    let workspace = await workspace(with: folder.place)
    let undo = workspace.project.undoManager
    select(["b"], in: workspace).remove()
    #expect(undo.undoActionName == "Remove Video")
    select(["a", "missing"], in: workspace).remove()
    #expect(undo.undoActionName == "Remove 2 Videos")
    #expect(names(in: workspace) == [["c"], ["wide"]] && workspace.selected.isEmpty)
    #expect(FileManager.default.fileExists(atPath: folder.place.appending(path: "b.mp4").path()))
    undo.undo()
    undo.undo()
    #expect(names(in: workspace) == [["a"], ["b"], ["c"], ["wide"], ["missing"]])
    #expect(workspace.media.closedFiles.count == 1)
  }

  /// `rowsCanBeMoved()` fails if a video lands in the wrong place, or if letting it go where it was
  /// is something that can be undone.
  @Test func rowsCanBeMoved() async throws {
    let folder = try videos()
    let workspace = await workspace(with: folder.place)
    let undo = workspace.project.undoManager
    workspace.moveClips(at: RangeSet([1..<2]), to: 2)
    #expect(undo.undoActionName == "Add")
    workspace.moveClips(at: RangeSet([0..<1, 3..<4]), to: 2)
    #expect(names(in: workspace) == [["b"], ["a"], ["wide"], ["c"], ["missing"]])
    #expect(undo.undoActionName == "Move 2 Videos")
    workspace.moveClips(at: RangeSet([4..<5]), to: 0)
    #expect(names(in: workspace)[0] == ["missing"] && undo.undoActionName == "Move Video")
  }

  /// `everyPlaceCanBeReachedWithoutAMouse()` fails if the commands for moving up and down leave out
  /// a place, or if they can be used when there is no place left.
  ///
  /// Videos that are apart come together with the first step, as if they had been dragged.
  @Test func everyPlaceCanBeReachedWithoutAMouse() async throws {
    let folder = try videos()
    let workspace = await workspace(with: folder.place)
    let before = workspace.project.snapshot
    #expect(!workspace.selected.canMoveUp && !workspace.selected.canMoveDown)
    _ = select(["a"], in: workspace)
    workspace.selected.moveUp()
    #expect(workspace.project.snapshot == before && !workspace.selected.canMoveUp)
    for place in 1...4 {
      #expect(workspace.selected.canMoveDown)
      workspace.selected.moveDown()
      #expect(names(in: workspace)[place] == ["a"])
    }
    workspace.selected.moveDown()
    #expect(names(in: workspace)[4] == ["a"] && !workspace.selected.canMoveDown)
    for place in (0...3).reversed() {
      #expect(workspace.selected.canMoveUp)
      workspace.selected.moveUp()
      #expect(names(in: workspace)[place] == ["a"])
    }
    #expect(workspace.project.snapshot == before)
    _ = select(["b", "wide"], in: workspace)
    workspace.selected.moveUp()
    #expect(names(in: workspace) == [["b"], ["wide"], ["a"], ["c"], ["missing"]])
    _ = select(["b", "a"], in: workspace)
    workspace.selected.moveDown()
    #expect(names(in: workspace) == [["wide"], ["c"], ["b"], ["a"], ["missing"]])
  }
}
