// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import OverlayModel
import Testing

/// `OverlayProjectTests` guards that nothing the user does to a project is final.
@Suite @MainActor struct OverlayProjectTests {
  /// `clip(_:)` invents a recording.
  ///
  /// - Parameter name: `String`. The name of its file.
  /// - Returns: `ProjectClip`. With one file, which does not exist.
  private func clip(_ name: String) -> ProjectClip {
    ProjectClip(MediaReference(URL(filePath: "/videos/\(name)")))
  }

  /// `step(of:_:)` does what the user does with one click.
  ///
  /// A running app ends each step by itself. In a test, nobody does.
  ///
  /// - Parameters:
  ///   - undoManager: `UndoManager`. Remembers the step.
  ///   - work: `() -> Void`. Changes something.
  private func step(of undoManager: UndoManager, _ work: () -> Void) {
    undoManager.beginUndoGrouping()
    work()
    undoManager.endUndoGrouping()
  }

  /// `everyChangeCanBeUndone()` fails if undoing or redoing loses something, or if the menu does
  /// not say what it would undo.
  @Test func everyChangeCanBeUndone() {
    let undoManager = UndoManager()
    undoManager.groupsByEvent = false
    let project = OverlayProject(undoManager: undoManager)
    let clips = [clip("a.mp4"), clip("b.mp4")]
    step(of: undoManager) { project.change("First") { $0.clips = [clips[0]] } }
    step(of: undoManager) { project.change("Second") { $0.clips.append(clips[1]) } }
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

  /// `nothingToUndoWithoutAChange()` fails if the user must undo several times before anything
  /// happens, or if a project that is as before asks to be saved.
  @Test func nothingToUndoWithoutAChange() {
    let undoManager = UndoManager()
    let project = OverlayProject(undoManager: undoManager)
    project.change("Nothing") { snapshot in
      snapshot.clips.append(clip("a.mp4"))
      snapshot.clips.removeLast()
    }
    #expect(!undoManager.canUndo)
  }
}
