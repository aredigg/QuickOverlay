// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import OverlayModel
import Testing

@testable import OverlayInterface

/// `ItemEditorTests` guards what the mouse does with the items on the video.
@Suite @MainActor struct ItemEditorTests {
  /// `settings` is where the editors of a test store what they remember.
  ///
  /// `TestSettings`. Empty at the beginning.
  private let settings = TestSettings()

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
    let (editor, ids) = (ItemEditor(of: project, remembering: settings), project.items.map(\.id))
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
    let editor = ItemEditor(of: project, remembering: settings)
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
    let (editor, item) = (ItemEditor(of: project, remembering: settings), project.items[2])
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
    let editor = ItemEditor(of: project, remembering: settings)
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
    let editor = ItemEditor(of: project, remembering: settings)
    editor.selection = [project.items[0].id]
    editor.drag(by: [50, 50], in: space, reach: 0)
    project.undoManager.undo()
    editor.drag(by: [60, 60], in: space, reach: 0)
    editor.release()
    #expect(project.items == ProjectSnapshot().items && project.undoManager.canRedo)
  }

  /// `itemsJumpFromCellToCell()` fails if items on the grid are between two cells, if they are
  /// pulled to lines as well, if several lose their places beside each other, if changing the way
  /// of placing moves something by itself, or if the app forgets the choice.
  @Test func itemsJumpFromCellToCell() {
    let project = project()
    let (editor, before) = (ItemEditor(of: project, remembering: settings), project.items)
    editor.mode = .grid
    #expect(project.items == before && ItemEditor(of: project, remembering: settings).mode == .grid)
    editor.selection = [before[0].id, before[2].id]
    let first = [(20.0, 540.0, 1380.0), (60, 540, 1500), (20, 540, 1380)]
    let second = [(59.0, 540.0, 1380.0), (61, 660, 1500), (-1000, 180, 1020)]
    for moves in [first, second] {
      for (way, left, right) in moves {
        editor.drag(by: [way, 0], in: space, reach: 10)
        #expect(places(in: project.items) == [[left, 300], [662, 300], [right, 780]], "\(way)")
        #expect(editor.guides.isEmpty)
      }
      editor.release()
    }
    #expect(project.snapshot.items.map(\.mode) == [.grid, .free, .grid])
    #expect(editor.item(at: [5, 245], in: space)?.id == before[0].id)
    editor.mode = .free
    editor.drag(by: [7, 9], in: space, reach: 0)
    editor.release()
    #expect(places(in: project.items)[0] == [187, 309] && project.items[0].mode == .free)
  }

  /// `itemsJumpToTheMouse()` fails if an item does not get to the position where the mouse is, if
  /// several do not get there together, or if an item that is added is stacked in the wrong order.
  @Test func itemsJumpToTheMouse() {
    let project = project()
    let (editor, ids) = (ItemEditor(of: project, remembering: settings), project.items.map(\.id))
    editor.mode = .position
    func middles() -> [SIMD2<Double>] {
      let layout = project.layout(in: space)
      return project.items.map { layout.frame(of: $0).middle }
    }
    editor.press(at: [360, 300], in: space, isAdding: false)
    editor.drag(by: [270, 0], in: space, reach: 10)
    #expect(middles() == [[216, 126], [662, 300], [1400, 800]])
    editor.drag(by: [290, 0], in: space, reach: 10)
    #expect(middles() == [[960, 126], [662, 300], [1400, 800]])
    editor.release()
    editor.press(at: [1400, 800], in: space, isAdding: true)
    editor.drag(by: [500, 200], in: space, reach: 10)
    editor.release()
    #expect(Set(middles()) == [[1704, 954], [1704, 786], [662, 300]])
    #expect(Set(project.items.map(\.id)) == Set(ids) && project.items[1].id == ids[1])
  }

  /// `nothingJumpsWhenTheWayChanges(from:)` fails if an item moves because the user places items in
  /// another way from now on, or if it jumps when the user takes it out of a stack or off the grid.
  ///
  /// - Parameter old: `PlacementMode`. How the item was placed before.
  /// - Throws: `any Error`. If the item is gone.
  @Test(arguments: PlacementMode.allCases) func nothingJumpsWhenTheWayChanges(
    from old: PlacementMode
  ) throws {
    let project = project()
    let (editor, id) = (ItemEditor(of: project, remembering: settings), project.items[0].id)
    func frame() throws -> ItemFrame {
      project.layout(in: space).frame(of: try #require(project.items.first { $0.id == id }))
    }
    editor.mode = old
    editor.press(at: [360, 300], in: space, isAdding: false)
    editor.drag(by: [25, 15], in: space, reach: 0)
    editor.release()
    let before = try frame()
    for mode in PlacementMode.allCases {
      editor.mode = mode
      #expect(try frame() == before)
    }
    editor.mode = .free
    editor.press(at: before.low + 10, in: space, isAdding: false)
    editor.drag(by: [5, 11], in: space, reach: 0)
    #expect(try frame() == before.moved(by: [5, 11]))
  }

  /// `aHeldKeyIsOneChange()` fails if the user has to undo every single step of an arrow key, if
  /// the project is saved while the key is held down, or if the arrow keys are taken away from the
  /// video although nothing can be moved with them.
  @Test func aHeldKeyIsOneChange() {
    let project = project()
    let (editor, id) = (ItemEditor(of: project, remembering: settings), project.items[2].id)
    for (hasKeys, selection) in [(true, []), (false, [id]), (true, [id])] as [(Bool, Set<UUID>)] {
      (editor.hasKeys, editor.selection) = (hasKeys, selection)
      #expect(editor.needsArrows == (hasKeys && !selection.isEmpty))
    }
    for _ in 0..<7 { editor.step(.left, units: 1, in: space) }
    #expect(places(in: project.items)[2] == [1393, 800])
    #expect(places(in: project.snapshot.items)[2] == [1400, 800])
    editor.release()
    #expect(project.undoManager.undoActionName == "Move Height Digits")
    #expect(places(in: project.snapshot.items)[2] == [1393, 800])
    project.undoManager.undo()
    #expect(places(in: project.items)[2] == [1400, 800])
    project.change("Lock") { $0.items[2].isLocked = true }
    editor.step(.left, units: 1, in: space)
    editor.release()
    #expect(!editor.needsArrows && project.undoManager.undoActionName == "Lock")
  }
}
