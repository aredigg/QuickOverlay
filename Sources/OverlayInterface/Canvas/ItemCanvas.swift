// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import OverlayModel
import SwiftUI

/// `ItemCanvas` lies on the video, and lets the user work with its items.
///
/// ## Purpose
///
/// The items themselves are drawn by the program that also draws the finished video. This only
/// shows what helps the user: which items are selected, and what they are being pulled to.
struct ItemCanvas: View {
  /// `reach` is how close an item must come to a line before it is pulled there.
  ///
  /// `Double`. In points, so that it feels the same in a small and in a large window.
  private static let reach = 7.0

  /// `workspace` holds the project.
  ///
  /// `ProjectWorkspace`. Knows what can be done with the items.
  private let workspace: ProjectWorkspace

  /// `arrows` are the keys that move items.
  ///
  /// `[KeyEquivalent: StepDirection]`. And where they move them.
  private static let arrows: [KeyEquivalent: StepDirection] = [
    .leftArrow: .left, .rightArrow: .right, .upArrow: .up, .downArrow: .down,
  ]

  /// `project` has the items.
  ///
  /// `OverlayProject`. Tells where they are.
  private var project: OverlayProject { workspace.project }

  /// `editor` knows what is selected.
  ///
  /// `ItemEditor`. Gets everything that happens with the mouse.
  private var editor: ItemEditor { workspace.editor }

  /// `areGuidesShown` tells if the lines that help to place items are always seen.
  ///
  /// `Bool`. Otherwise, a line is only seen when an item is pulled to it.
  private let areGuidesShown: Bool

  /// `space` is the width and height of the picture.
  ///
  /// `SIMD2<Double>`. In units of 1/1080 of its shorter side.
  private let space: SIMD2<Double>

  /// `unit` is how many points a unit has.
  ///
  /// `Double`. Depends on the size of the window.
  private let unit: Double

  /// `isFollowing` tells if items follow the mouse exactly.
  ///
  /// `Bool`. `true` while Command is held.
  @State private var isFollowing = false

  /// `isFocused` tells if the keys are for the items.
  ///
  /// `Bool`. `true` after a click on the video.
  @FocusState private var isFocused: Bool

  /// `isActive` tells if the window is at the front.
  ///
  /// `Bool`. Otherwise, nobody tells when a key is released.
  @Environment(\.appearsActive) private var isActive

  /// `isPressed` tells if the mouse is down.
  ///
  /// `Bool`. Only the first moment of a press selects something.
  @State private var isPressed = false

  /// `init(in:space:unit:)` creates the canvas.
  ///
  /// - Parameters:
  ///   - workspace: `ProjectWorkspace`. Has the items, and the editor that changes them.
  ///   - space: `SIMD2<Double>`. The width and height of the picture, in units of the overlay.
  ///   - unit: `Double`. How many points such a unit has.
  init(in workspace: ProjectWorkspace, space: SIMD2<Double>, unit: Double) {
    self.workspace = workspace
    areGuidesShown = workspace.areGuidesShown
    (self.space, self.unit) = (space, unit)
  }

  /// `body` is the frames and the lines.
  ///
  /// `some View`. As large as the picture. The mouse also works while another window is at the
  /// front. After a click, the keys are for the items.
  var body: some View {
    let layout = project.layout(in: space)
    ZStack(alignment: .topLeading) {
      Color.clear.contentShape(.rect).contextMenu { ItemMenu([], in: workspace) }
      if areGuidesShown { GuideLines(margin: OverlayItem.margin * unit) }
      if editor.isMoving, editor.mode != .free {
        GridLines(editor.mode == .grid ? layout.grid.counts : [3, 3])
      }
      ForEach(project.items.filter { !$0.isHidden }) { item in
        let frame = layout.frame(of: item)
        let isSelected = editor.selection.contains(item.id)
        Color.clear
          .overlay { if isSelected { SelectionFrame(isLocked: item.isLocked) } }
          .contentShape(.rect)
          .contextMenu {
            ItemMenu(isSelected ? editor.selection : [item.id], in: workspace)
          }
          .frame(width: frame.size.x * unit, height: frame.size.y * unit)
          .offset(x: frame.low.x * unit, y: frame.low.y * unit)
      }
      ForEach(editor.guides, id: \.self) { guide in
        Color.pink
          .frame(
            width: guide.isVertical ? 1 : space.x * unit,
            height: guide.isVertical ? space.y * unit : 1
          )
          .offset(
            x: guide.isVertical ? guide.position * unit - 0.5 : 0,
            y: guide.isVertical ? 0 : guide.position * unit - 0.5)
      }
    }
    .gesture(press)
    .allowsWindowActivationEvents()
    .focusable(interactions: .edit)
    .focused($isFocused)
    .onChange(of: [isFocused, isActive]) {
      editor.hasKeys = isFocused
      if editor.isStepping { editor.release() }
    }
    .onKeyPress(keys: Set(Self.arrows.keys), phases: .all, action: step)
    .focusEffectDisabled()
    #if os(macOS)
      .onDeleteCommand(perform: removal)
      .onExitCommand { editor.selection = [] }
      .onCommand(#selector((any StandardCommands).selectAll(_:))) {
        editor.selection = Set(project.items.map(\.id))
      }
      .onModifierKeysChanged(mask: .command) { _, keys in
        isFollowing = keys.contains(.command)
      }
    #endif
  }

  /// `press` lets the user select and move items.
  ///
  /// `some Gesture`. Begins as soon as the mouse is pressed. With Shift or Command, a click adds to
  /// the selection. The keys that count are those of the click itself. iPadOS does not tell them.
  private var press: some Gesture {
    #if os(macOS)
      following(DragGesture(minimumDistance: 0).modifiers(.command), isAdding: true)
        .exclusively(
          before: following(DragGesture(minimumDistance: 0).modifiers(.shift), isAdding: true)
        )
        .exclusively(before: following(DragGesture(minimumDistance: 0), isAdding: false))
    #else
      following(DragGesture(minimumDistance: 0), isAdding: false)
    #endif
  }

  /// `following(_:isAdding:)` lets a gesture select and move items.
  ///
  /// - Parameters:
  ///   - gesture: `some Gesture<DragGesture.Value>`. Tells where the mouse is.
  ///   - isAdding: `Bool`. Whether a click adds to the selection.
  /// - Returns: `some Gesture`. The same gesture, with what it does.
  private func following(
    _ gesture: some Gesture<DragGesture.Value>, isAdding: Bool
  ) -> some Gesture {
    gesture
      .onChanged { follow($0, isAdding: isAdding) }
      .onEnded { _ in
        isPressed = false
        editor.release()
      }
  }

  /// `removal` takes the selected items off the video.
  ///
  /// `(() -> Void)?`. `nil` if nothing can be removed. macOS then dims the command.
  private var removal: (() -> Void)? {
    let items = workspace.selectedItems
    return items.canPerform(.remove) ? { items.perform(.remove) } : nil
  }

  /// `step(_:)` moves the selected items with an arrow key.
  ///
  /// - Parameter key: `KeyPress`. Free items go ten times as far if Shift is held.
  /// - Returns: `KeyPress.Result`. The key is not used if nothing is selected that can be moved.
  private func step(_ key: KeyPress) -> KeyPress.Result {
    guard editor.needsArrows, let direction = Self.arrows[key.key],
      key.modifiers.isDisjoint(with: [.command, .option, .control])
    else { return .ignored }
    if key.phase == .up {
      editor.release()
    } else {
      editor.step(direction, units: key.modifiers.contains(.shift) ? 10 : 1, in: space)
    }
    return .handled
  }

  /// `follow(_:isAdding:)` does what the user wants with the mouse.
  ///
  /// A hand is never quite still, so the first few points do not move anything.
  ///
  /// - Parameters:
  ///   - drag: `DragGesture.Value`. Where the mouse was pressed, and where it is now.
  ///   - isAdding: `Bool`. Whether a click adds to the selection.
  private func follow(_ drag: DragGesture.Value, isAdding: Bool) {
    if !isPressed {
      let start = SIMD2(drag.startLocation.x, drag.startLocation.y) / unit
      editor.press(at: start, in: space, isAdding: isAdding)
      isPressed = true
    }
    let way = SIMD2<Double>(drag.translation.width, drag.translation.height)
    guard editor.isMoving || max(abs(way.x), abs(way.y)) >= 3 else { return }
    editor.drag(by: way / unit, in: space, reach: isFollowing ? 0 : Self.reach / unit)
  }
}
