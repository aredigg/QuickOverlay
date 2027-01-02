// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import MovieContainer
import Observation
import OverlayFoundation
import OverlayModel
import Synchronization
import Testing

/// `OverlayProjectTests` guards that nothing the user does to a project is final.
@Suite @MainActor struct OverlayProjectTests {
  /// `clip(_:)` invents a recording.
  ///
  /// - Parameter name: `String`. The name of its file.
  /// - Returns: `ProjectClip`. With one file, which does not exist.
  private func clip(_ name: String) -> ProjectClip {
    let identity = MovieIdentity(size: 1, fingerprint: Data())
    return ProjectClip(
      MediaReference(URL(filePath: "/videos/\(name)"), bookmark: nil, identity: identity))
  }

  /// `everyChangeCanBeUndone()` fails if undoing or redoing loses something, if two changes can
  /// only be undone together, or if the menu does not say what it would undo.
  @Test func everyChangeCanBeUndone() {
    let project = OverlayProject()
    let undoManager = project.undoManager
    let clips = [clip("a.mp4"), clip("b.mp4")]
    project.change("First") { $0.clips = [clips[0]] }
    project.change("Second") { $0.clips.append(clips[1]) }
    #expect(project.snapshot.clips == clips && undoManager.undoActionName == "Second")
    undoManager.undo()
    #expect(project.snapshot.clips == [clips[0]] && undoManager.undoActionName == "First")
    undoManager.undo()
    #expect(project.snapshot.clips.isEmpty && !undoManager.canUndo)
    undoManager.redo()
    undoManager.redo()
    #expect(project.snapshot.clips == clips && !undoManager.canRedo)
    #expect(undoManager.undoActionName == "Second")
  }

  /// `everybodySeesAChange()` fails if the window still shows the old state after a project was
  /// changed or opened.
  @Test func everybodySeesAChange() {
    let project = OverlayProject()
    let changes: [() -> Void] = [
      { project.change("First") { $0.clips = [clip("a.mp4")] } },
      { project.undoManager.undo() }, { project.restore(ProjectSnapshot()) },
    ]
    let count = Mutex(0)
    for change in changes {
      withObservationTracking {
        _ = project.snapshot
      } onChange: {
        count.withLock { $0 += 1 }
      }
      change()
    }
    #expect(count.withLock { $0 } == 3)
  }

  /// `aChangeIsNoticedAtOnce()` fails if macOS learns only with the next click that there is
  /// something to save.
  ///
  /// Videos arrive some time after they were dropped. If the Mac was shut down before the next
  /// click, they would be lost. Text fields must still be able to add steps of their own.
  @Test func aChangeIsNoticedAtOnce() {
    let project = OverlayProject()
    var steps = 0
    let observer = NotificationCenter.default.addObserver(
      of: project.undoManager, for: .didCloseUndoGroup
    ) { _ in steps += 1 }
    project.change("First") { $0.clips = [clip("a.mp4")] }
    #expect(steps == 1 && project.undoManager.groupingLevel == 0)
    #expect(project.undoManager.groupsByEvent)
    NotificationCenter.default.removeObserver(observer)
  }

  /// `placesAreNoChanges()` fails if watching a video is something that the user could undo, if the
  /// place in a video is lost because something else is undone, or if a project seems to have new
  /// places although nothing was seen.
  @Test func placesAreNoChanges() {
    let project = OverlayProject()
    let clips = [clip("a.mp4"), clip("b.mp4")]
    let (start, later) = (VideoTime(nanoseconds: 0), VideoTime(nanoseconds: 5))
    project.change("First") { $0.clips = clips }
    project.change("Second") { $0.clips.reverse() }
    project.note(clips[1].id, at: start)
    project.note(clip("c.mp4").id, at: later)
    #expect(!project.hasNewPlaces && project.snapshot.seen == nil)
    project.note(clips[0].id, at: later)
    #expect(project.hasNewPlaces && project.undoManager.undoActionName == "Second")
    for change in [project.undoManager.undo, project.undoManager.redo] {
      change()
      let places = project.snapshot.clips.sorted { $0.name < $1.name }.map(\.place)
      #expect(places == [later, nil] && project.snapshot.seen == clips[0].id)
    }
    project.note(clips[0].id, at: start)
    #expect(project.snapshot.clips.allSatisfy { $0.place == nil })
  }

  /// `nothingToUndoWithoutAChange()` fails if the user must undo several times before anything
  /// happens, or if a project that is as before asks to be saved.
  @Test func nothingToUndoWithoutAChange() {
    let project = OverlayProject()
    project.change("Nothing") { snapshot in
      snapshot.clips.append(clip("a.mp4"))
      snapshot.clips.removeLast()
    }
    #expect(!project.undoManager.canUndo)
  }
}
