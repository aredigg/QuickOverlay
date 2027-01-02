// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import OverlayModel
import TestSupport
import Testing

@testable import OverlayInterface

/// `UndoTests` guards that the user can try out everything without fear.
@Suite @MainActor struct UndoTests {
  /// `everythingCanBeUndone(seed:)` fails if a change to the items cannot be undone in one step, if
  /// doing it again gives something else, or if the menu does not say what it was.
  ///
  /// 300 changes of all kinds follow each other in an order that nobody has thought of.
  ///
  /// - Parameter seed: `UInt64`. Decides about the order.
  @Test(arguments: [1, 2, 3] as [UInt64]) func everythingCanBeUndone(seed: UInt64) {
    let workspace = ProjectWorkspace(OverlayProject())
    let (project, settings) = (workspace.project, TestSettings())
    let editor = ItemEditor(of: project, remembering: settings)
    let space = SIMD2<Double>(1920, 1080)
    var generator = SeededGenerator(seed: seed)
    var (states, names) = ([project.snapshot], [String]())
    for _ in 0..<300 {
      let kind = Int.random(in: 0..<14, using: &generator)
      let first = Int.random(in: 0..<1000, using: &generator)
      let second = Int.random(in: 0..<1000, using: &generator)
      let items = project.items
      let chosen = items.enumerated().filter { ($0.offset + first) % 3 == 0 }.map(\.element.id)
      (workspace.editor.selection, editor.selection) = (Set(chosen), Set(chosen))
      editor.mode = PlacementMode.allCases[second % 3]
      switch kind {
      case 0, 1:
        let templates = ItemMeasure.allCases.map { ItemTemplate($0, as: .digits) }
        workspace.add(templates[first % templates.count])
      case 2:
        editor.press(at: [Double(first), Double(second)], in: space, isAdding: true)
        editor.drag(by: [Double(second), Double(first) / 2], in: space, reach: 7)
        editor.release()
      case 3:
        for _ in 0...first % 4 {
          editor.step(StepDirection.allCases[second % 4], units: 10, in: space)
        }
        editor.release()
      default: workspace.selectedItems.perform(ItemCommand.allCases[kind - 4])
      }
      #expect(project.draft == nil)
      guard project.snapshot != states.last else { continue }
      states.append(project.snapshot)
      names.append(project.undoManager.undoActionName)
    }
    #expect(states.count > 100 && names.allSatisfy { !$0.isEmpty })
    for (state, name) in zip(states.dropLast(), names).reversed() {
      #expect(project.undoManager.undoActionName == name)
      project.undoManager.undo()
      #expect(project.snapshot == state)
    }
    #expect(!project.undoManager.canUndo)
    for (state, name) in zip(states.dropFirst(), names) {
      #expect(project.undoManager.redoActionName == name)
      project.undoManager.redo()
      #expect(project.snapshot == state)
    }
    #expect(!project.undoManager.canRedo)
  }
}
