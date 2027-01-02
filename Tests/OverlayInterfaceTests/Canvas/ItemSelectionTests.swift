// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import OverlayModel
import Testing

@testable import OverlayInterface

/// `ItemSelectionTests` guards the commands for the items on the video.
@Suite @MainActor struct ItemSelectionTests {
  /// `workspace()` makes a project with three items that cover each other.
  ///
  /// - Returns: `ProjectWorkspace`. The second item is locked, and the first two are selected.
  private func workspace() -> ProjectWorkspace {
    let workspace = ProjectWorkspace(OverlayProject())
    workspace.project.change("Add") {
      $0.items = [500.0, 600, 700].map {
        OverlayItem(ItemTemplate(.height, as: .digits), at: [$0, 400], in: [1920, 1080])
      }
      $0.items[1].isLocked = true
    }
    workspace.editor.selection = Set(workspace.project.items.prefix(2).map(\.id))
    return workspace
  }

  /// `everyCommandIsOneChange(_:name:count:)` fails if a command does nothing, if it cannot be
  /// undone at once, if the menu does not tell what would be undone, if a locked item is
  /// removed, or if the originals are still selected instead of their copies.
  ///
  /// - Parameters:
  ///   - command: `ItemCommand`. The command.
  ///   - name: `String`. What the menu must show after "Undo".
  ///   - count: `Int`. How many items must be selected afterwards.
  @Test(
    arguments: [
      (.duplicate, "Duplicate 2 Items", 2), (.front, "Change Order", 2),
      (.forward, "Change Order", 2), (.lock, "Lock Height Digits", 2),
      (.unlock, "Unlock Height Digits", 2), (.hide, "Hide 2 Items", 0),
      (.remove, "Remove Height Digits", 1),
    ] as [(ItemCommand, String, Int)])
  func everyCommandIsOneChange(_ command: ItemCommand, name: String, count: Int) {
    let workspace = workspace()
    let (project, before) = (workspace.project, workspace.project.items)
    #expect(workspace.selectedItems.canPerform(command))
    workspace.selectedItems.perform(command)
    #expect(project.undoManager.undoActionName == name && project.items != before)
    let (chosen, old) = (workspace.selectedItems.items.map(\.id), before.map(\.id))
    #expect(
      chosen.count == count
        && chosen.contains(where: old.contains) != (command == .duplicate || count == 0))
    #expect(project.items.contains { $0.id == before[1].id })
    project.undoManager.undo()
    #expect(project.items == before && project.undoManager.undoActionName == "Add")
  }

  /// `uselessCommandsAreDimmed()` fails if the menu offers a command that would change nothing, or
  /// if such a command can be undone.
  @Test func uselessCommandsAreDimmed() {
    let workspace = workspace()
    workspace.editor.selection = []
    #expect(ItemCommand.allCases.allSatisfy { !workspace.selectedItems.canPerform($0) })
    workspace.editor.selection = [workspace.project.items[1].id]
    #expect(!workspace.selectedItems.canPerform(.lock))
    #expect(!workspace.selectedItems.canPerform(.remove))
    workspace.editor.selection = [workspace.project.items[2].id]
    for command in [.front, .forward, .unlock, .showAll] as [ItemCommand] {
      #expect(!workspace.selectedItems.canPerform(command))
      workspace.selectedItems.perform(command)
    }
    #expect(workspace.project.undoManager.undoActionName == "Add")
  }

  /// `hiddenItemsComeBack()` fails if a hidden item can still be clicked or changed, or if the user
  /// cannot bring it back.
  @Test func hiddenItemsComeBack() {
    let workspace = workspace()
    let (editor, ids) = (workspace.editor, workspace.project.items.map(\.id))
    editor.selection = [ids[2]]
    workspace.selectedItems.perform(.hide)
    for point in [[860, 400], [0, 0]] as [SIMD2<Double>] {
      #expect(editor.item(at: point, in: [1920, 1080]) == nil)
    }
    editor.selection = Set(ids)
    workspace.selectedItems.perform(.duplicate)
    #expect(workspace.project.items.count == 5)
    workspace.selectedItems.perform(.showAll)
    #expect(workspace.project.items.allSatisfy { !$0.isHidden } && editor.selection == [ids[2]])
    #expect(workspace.project.undoManager.undoActionName == "Show All Items")
  }

  /// `lockedItemsStay(as:)` fails if the mouse moves a locked item, or if it keeps others that are
  /// selected from being moved.
  ///
  /// - Parameter mode: `PlacementMode`. How the items are placed.
  @Test(arguments: PlacementMode.allCases) func lockedItemsStay(as mode: PlacementMode) {
    let (workspace, settings) = (workspace(), TestSettings())
    let (project, before) = (workspace.project, workspace.project.items)
    let editor = ItemEditor(of: project, remembering: settings)
    (editor.mode, editor.selection) = (mode, [before[1].id])
    editor.drag(by: [300, 300], in: [1920, 1080], reach: 0)
    editor.release()
    #expect(project.items == before && project.undoManager.undoActionName == "Add")
    editor.selection = Set(before.map(\.id))
    editor.drag(by: [300, 300], in: [1920, 1080], reach: 0)
    editor.release()
    #expect(project.items[1] == before[1] && project.items[0] != before[0])
    #expect(project.undoManager.undoActionName == "Move 2 Items")
  }
}
