// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import Observation
import OverlayModel

/// `ItemEditor` lets the user select and move the items on the video.
///
/// ## Purpose
///
/// Holds what belongs to the window and not to the project: which items are selected, and what is
/// happening with the mouse. However far something is moved, it is one change that can be undone.
@Observable @MainActor final class ItemEditor {
  /// `Move` is a move that has begun.
  ///
  /// ## Purpose
  ///
  /// Every step is calculated from the beginning. Otherwise, an item would never get away from a
  /// line that it was pulled to.
  private struct Move {
    /// `items` are all items before the move.
    ///
    /// `[OverlayItem]`. From back to front.
    let items: [OverlayItem]

    /// `layout` is where they were.
    ///
    /// `ItemLayout`. On the picture that the user sees.
    let layout: ItemLayout

    /// `start` is where the mouse was pressed.
    ///
    /// `SIMD2<Double>`. From the top left corner of the picture.
    let start: SIMD2<Double>

    /// `frame` is the space that the selected items took.
    ///
    /// `ItemFrame`. Of all of them together.
    let frame: ItemFrame
  }

  /// `selection` stands for the selected items.
  ///
  /// `Set<OverlayItem.ID>`. Can also have items that are gone, for example after undoing.
  var selection: Set<OverlayItem.ID> = []

  /// `mode` is how items are placed from now on.
  ///
  /// `PlacementMode`. Changing it does not move anything. The app remembers it.
  var mode: PlacementMode {
    didSet { settings.set(mode.rawValue, forKey: Self.key) }
  }

  /// `key` is the name under which the mode is stored.
  ///
  /// `String`. In the settings of the app.
  private static let key = "placementMode"

  /// `settings` is where the mode is stored.
  ///
  /// `UserDefaults`. Those of the app, or others in a test.
  private let settings: UserDefaults

  /// `guides` are the lines that the moved items were pulled to.
  ///
  /// `[SnappedMove.Guide]`. Empty while nothing is moved.
  private(set) var guides: [SnappedMove.Guide] = []

  /// `project` has the items.
  ///
  /// `OverlayProject`. All changes end up there.
  private let project: OverlayProject

  /// `move` is what the user is doing.
  ///
  /// `Move?`. `nil` if nothing is being moved.
  @ObservationIgnored private var move: Move?

  /// `pressed` is where the mouse was pressed last.
  ///
  /// `SIMD2<Double>`. From the top left corner of the picture.
  @ObservationIgnored private var pressed = SIMD2<Double>.zero

  /// `leaving` is the item that will not be selected any more when the mouse is released.
  ///
  /// `OverlayItem.ID?`. `nil` if there is none, or if the items are moved instead. Command takes an
  /// item away from the selection, but it also lets items follow the mouse exactly.
  @ObservationIgnored private var leaving: OverlayItem.ID?

  /// `isStepping` tells if an arrow key is held down.
  ///
  /// `Bool`. Then there is a change that has not ended.
  @ObservationIgnored private(set) var isStepping = false

  /// `hasKeys` tells if the keys are for the items.
  ///
  /// `Bool`. `true` after a click on the video, until the user clicks elsewhere.
  var hasKeys = false

  /// `needsArrows` tells if the arrow keys move items.
  ///
  /// `Bool`. Otherwise, they step through the pictures of the video.
  var needsArrows: Bool { hasKeys && !movable.isEmpty }

  /// `isMoving` tells if something is being moved.
  ///
  /// `Bool`. `false` while the mouse is only pressed.
  var isMoving: Bool { move != nil }

  /// `init(of:remembering:)` begins with nothing selected.
  ///
  /// - Parameters:
  ///   - project: `OverlayProject`. Has the items.
  ///   - settings: `UserDefaults`. Where the app remembers how items are placed.
  init(of project: OverlayProject, remembering settings: UserDefaults = .standard) {
    (self.project, self.settings) = (project, settings)
    let stored = settings.string(forKey: Self.key)
    mode = stored.flatMap(PlacementMode.init) ?? .free
  }

  /// `selected` are the selected items.
  ///
  /// `[OverlayItem]`. From back to front. Hidden ones are left out.
  var selected: [OverlayItem] {
    project.items.filter { selection.contains($0.id) && !$0.isHidden }
  }

  /// `movable` are the selected items that are not locked.
  ///
  /// `[OverlayItem]`. From back to front.
  private var movable: [OverlayItem] { selected.filter { !$0.isLocked } }

  /// `item(at:in:)` finds the item below the mouse.
  ///
  /// - Parameters:
  ///   - point: `SIMD2<Double>`. From the top left corner of the picture.
  ///   - space: `SIMD2<Double>`. The width and height of the picture.
  /// - Returns: `OverlayItem?`. The one that is seen there. `nil` if there is none.
  func item(at point: SIMD2<Double>, in space: SIMD2<Double>) -> OverlayItem? {
    let layout = project.layout(in: space)
    return project.items.last { !$0.isHidden && layout.frame(of: $0).contains(point) }
  }

  /// `press(at:in:isAdding:)` selects what is below the mouse.
  ///
  /// If one of several selected items is pressed, all of them stay selected, so that they can be
  /// moved together.
  ///
  /// - Parameters:
  ///   - point: `SIMD2<Double>`. From the top left corner of the picture.
  ///   - space: `SIMD2<Double>`. The width and height of the picture.
  ///   - isAdding: `Bool`. If `true`, the item is added to those that are selected. If it is one of
  ///     them already, it is taken away when the mouse is released, unless it was moved.
  func press(at point: SIMD2<Double>, in space: SIMD2<Double>, isAdding: Bool) {
    pressed = point
    let item = item(at: point, in: space)?.id
    if isAdding {
      leaving = item.flatMap { selection.contains($0) ? $0 : nil }
      if let item { selection.insert(item) }
    } else if item.map(selection.contains) != true {
      selection = item.map { [$0] } ?? []
    }
  }

  /// `drag(by:in:reach:)` moves the selected items that are not locked.
  ///
  /// At a set position, they jump to where the mouse is. Otherwise, they move as far as the mouse.
  /// If the project changes meanwhile, because the user has pressed ⌘Z for example, the move is
  /// given up.
  ///
  /// - Parameters:
  ///   - way: `SIMD2<Double>`. How far the mouse was moved since it was pressed.
  ///   - space: `SIMD2<Double>`. The width and height of the picture.
  ///   - reach: `Double`. How close they must come to a line before they are pulled there. 0 if
  ///     they shall follow the mouse exactly.
  func drag(by way: SIMD2<Double>, in space: SIMD2<Double>, reach: Double) {
    let layout = move?.layout ?? project.layout(in: space)
    if move == nil, let frame = ItemFrame(movable.map(layout.frame)) {
      move = Move(items: project.items, layout: layout, start: pressed, frame: frame)
      (project.draft, leaving) = (project.items, nil)
    }
    guard let move, project.draft != nil else { return }
    let ids = Set(movable.map(\.id))
    guard mode != .position else {
      project.draft = move.items.stacking(ids, at: move.start + way, in: space)
      return
    }
    let others = move.items.filter { !ids.contains($0.id) && !$0.isHidden }.map(layout.frame)
    let snapped = SnappedMove(
      of: move.frame, by: way, among: others, in: space, reach: mode == .free ? reach : 0)
    guides = snapped.guides
    project.draft = move.items.map {
      guard ids.contains($0.id) else { return $0 }
      return $0.placed(at: layout.frame(of: $0).moved(by: snapped.offset), in: layout, as: mode)
    }
  }

  /// `step(_:units:in:)` moves the selected items that are not locked by one step.
  ///
  /// As long as the key is held down, this is one change. It ends with ``release()``.
  ///
  /// - Parameters:
  ///   - direction: `StepDirection`. Where they go.
  ///   - units: `Double`. How far items are moved that were placed freely.
  ///   - space: `SIMD2<Double>`. The width and height of the picture.
  func step(_ direction: StepDirection, units: Double, in space: SIMD2<Double>) {
    guard move == nil, !movable.isEmpty else { return }
    project.draft = project.items.stepping(
      Set(movable.map(\.id)), direction, units: units, in: project.layout(in: space))
    isStepping = true
  }

  /// `release()` ends the move, which can then be undone.
  func release() {
    if let leaving { selection.remove(leaving) }
    leaving = nil
    guard move != nil || isStepping else { return }
    isStepping = false
    let (items, moved) = (project.draft, movable)
    (move, guides, project.draft) = (nil, [], nil)
    guard let items, let first = moved.first else { return }
    let name: LocalizedStringResource =
      moved.count == 1
      ? .moveItem(name: String(localized: first.template.name)) : .moveItems(count: moved.count)
    project.change(name) { $0.items = items }
  }
}
