// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import OverlayModel
import Testing

@testable import OverlayInterface

/// `ItemEditorTests` guards what the mouse does with the items on the video.
@Suite @MainActor struct ItemEditorTests {
  /// `space` is the size of the picture.
  ///
  /// `SIMD2<Double>`. That of a normal video.
  private let space = SIMD2<Double>(1920, 1080)

  /// `project()` makes a project with three items of 324 × 144.
  ///
  /// - Returns: `OverlayProject`. The second one covers the right half of the first one, and the
  ///   third one is alone.
  private func project() -> OverlayProject {
    let project = OverlayProject()
    let places: [SIMD2<Double>] = [[500, 300], [662, 300], [1400, 800]]
    project.change("Add") {
      $0.items = places.map { OverlayItem(ItemTemplate(.height, as: .digits), at: $0, in: space) }
    }
    return project
  }

  /// `places(in:)` tells where the items are.
  ///
  /// - Parameter items: `[OverlayItem]`. The items.
  /// - Returns: `[SIMD2<Double>]`. The middle of each of them.
  private func places(in items: [OverlayItem]) -> [SIMD2<Double>] {
    items.map { $0.place.point(in: space) }
  }

  /// `aClickSelectsWhatIsSeen()` fails if an item is selected that is hidden at this place, if the
  /// user cannot select several or none, or if several that are selected cannot be taken together.
  @Test func aClickSelectsWhatIsSeen() {
    let project = project()
    let (editor, ids) = (ItemEditor(of: project), project.items.map(\.id))
    let clicks: [(SIMD2<Double>, Bool, [Int])] = [
      ([600, 300], false, [1]), ([400, 300], false, [0]), ([1400, 800], true, [0, 2]),
      ([400, 300], false, [0, 2]), ([1400, 800], true, [0]), ([20, 20], true, [0]),
      ([20, 20], false, []),
    ]
    for (point, isAdding, expected) in clicks {
      editor.press(at: point, in: space, isAdding: isAdding)
      editor.release()
      #expect(editor.selected.map(\.id) == expected.map { ids[$0] }, "\(point)")
    }
  }

  /// `aMoveIsOneChange()` fails if the user has to undo every step of the mouse, if a move is saved
  /// before it has ended, if the items do not keep their distance, or if a move that ends where it
  /// began can be undone.
  @Test func aMoveIsOneChange() {
    let project = project()
    let editor = ItemEditor(of: project)
    let before = places(in: project.items)
    editor.selection = Set(project.items.prefix(2).map(\.id))
    for way in [[40, 10], [90, 50], [200, 130]] as [SIMD2<Double>] {
      editor.drag(by: way, in: space, reach: 0)
      #expect(places(in: project.items) == [before[0] + way, before[1] + way, before[2]])
      #expect(places(in: project.snapshot.items) == before)
    }
    editor.release()
    #expect(places(in: project.snapshot.items)[0] == before[0] + [200, 130])
    #expect(project.undoManager.undoActionName == "Move 2 Items" && !editor.isMoving)
    project.undoManager.undo()
    #expect(places(in: project.items) == before)
    editor.drag(by: [30, 30], in: space, reach: 0)
    editor.drag(by: .zero, in: space, reach: 0)
    editor.release()
    #expect(project.undoManager.undoActionName == "Add" && project.undoManager.canRedo)
  }

  /// `commandDoesNotStopAMove()` fails if the user cannot move a selected item while Command is
  /// held, because this also takes items away from the selection.
  @Test func commandDoesNotStopAMove() {
    let project = project()
    let (editor, item) = (ItemEditor(of: project), project.items[2])
    editor.selection = [item.id]
    editor.press(at: [1400, 800], in: space, isAdding: true)
    editor.drag(by: [0, -50], in: space, reach: 0)
    editor.release()
    #expect(places(in: editor.selected) == [[1400, 750]])
  }

  /// `itemsGetAwayFromALine()` fails if the lines are not shown while an item is at them, if they
  /// stay afterwards, or if an item that was pulled to a line cannot leave it.
  @Test func itemsGetAwayFromALine() {
    let project = project()
    let editor = ItemEditor(of: project)
    editor.selection = [project.items[2].id]
    for (way, place) in [(-437.0, 960.0), (-444, 960), (-470, 930)] {
      editor.drag(by: [way, 30], in: space, reach: 10)
      #expect(places(in: project.items)[2].x == place && editor.guides.isEmpty == (place != 960))
    }
    editor.drag(by: [-437, 30], in: space, reach: 10)
    editor.release()
    #expect(editor.guides.isEmpty && places(in: project.snapshot.items)[2].x == 960)
  }

  /// `undoingWins()` fails if an item that is being moved brings back what the user has just
  /// undone.
  @Test func undoingWins() {
    let project = project()
    let editor = ItemEditor(of: project)
    editor.selection = [project.items[0].id]
    editor.drag(by: [50, 50], in: space, reach: 0)
    project.undoManager.undo()
    editor.drag(by: [60, 60], in: space, reach: 0)
    editor.release()
    #expect(project.items == ProjectSnapshot().items && project.undoManager.canRedo)
  }
}
