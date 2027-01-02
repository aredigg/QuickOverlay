// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import OverlayModel

/// `ItemSelection` is some items on the video, and what can be done with them.
///
/// ## Purpose
///
/// The menu bar, the keys, and the menu that opens at the mouse offer the same commands. Here it is
/// decided what is possible, so that all of them agree.
@MainActor public struct ItemSelection {
  /// `items` are the items.
  ///
  /// `[OverlayItem]`. From back to front. Those that are hidden or gone are left out.
  let items: [OverlayItem]

  /// `workspace` holds the project.
  ///
  /// `ProjectWorkspace`. The commands change its project.
  let workspace: ProjectWorkspace

  /// `init(_:in:)` prepares the commands.
  ///
  /// - Parameters:
  ///   - ids: `Set<OverlayItem.ID>`. Stands for the items.
  ///   - workspace: `ProjectWorkspace`. Holds the project.
  init(_ ids: Set<OverlayItem.ID>, in workspace: ProjectWorkspace) {
    items = workspace.project.items.filter { ids.contains($0.id) && !$0.isHidden }
    self.workspace = workspace
  }

  /// `ids` stand for the items.
  ///
  /// `Set<OverlayItem.ID>`. Empty if nothing is selected.
  var ids: Set<OverlayItem.ID> { Set(items.map(\.id)) }

  /// `layout` is where all items are.
  ///
  /// `ItemLayout`. On the picture that is seen now.
  var layout: ItemLayout { workspace.project.layout(in: workspace.space) }

  /// `ordered(_:)` tries out another order.
  ///
  /// - Parameter order: `ItemOrder`. Where the items go.
  /// - Returns: `[OverlayItem]`. All items of the project.
  private func ordered(_ order: ItemOrder) -> [OverlayItem] {
    workspace.project.items.ordering(ids, to: order, in: layout)
  }

  /// `canPerform(_:)` tells whether a command would do something.
  ///
  /// - Parameter command: `ItemCommand`. The command.
  /// - Returns: `Bool`. `false` if the menu should dim it.
  public func canPerform(_ command: ItemCommand) -> Bool {
    switch command {
    case .duplicate, .hide: !items.isEmpty
    case .lock, .remove: items.contains { !$0.isLocked }
    case .unlock: items.contains(where: \.isLocked)
    case .showAll: workspace.project.items.contains(where: \.isHidden)
    case .front, .forward, .backward, .back:
      command.order.map { ordered($0) != workspace.project.items } ?? false
    }
  }

  /// `perform(_:)` does it, as one change that can be undone.
  ///
  /// Copies are selected afterwards, and hidden or removed items are not selected any more. Items
  /// that are locked are not removed.
  ///
  /// - Parameter command: `ItemCommand`. The command. Nothing happens if it is not possible.
  public func perform(_ command: ItemCommand) {
    guard canPerform(command) else { return }
    let (project, editor) = (workspace.project, workspace.editor)
    switch command {
    case .duplicate:
      let (all, copies) = project.items.duplicating(ids, in: layout)
      project.change(name(of: command, for: items)) { $0.items = all }
      editor.selection = copies
    case .front, .forward, .backward, .back:
      guard let all = command.order.map(ordered) else { return }
      project.change(name(of: command, for: items)) { $0.items = all }
    case .lock: change(items.filter { !$0.isLocked }, by: command) { $0.isLocked = true }
    case .unlock: change(items.filter(\.isLocked), by: command) { $0.isLocked = false }
    case .hide:
      change(items, by: command) { $0.isHidden = true }
      editor.selection.subtract(ids)
    case .showAll:
      let hidden = project.items.filter(\.isHidden)
      change(hidden, by: command) { $0.isHidden = false }
      editor.selection = Set(hidden.map(\.id))
    case .remove:
      let removed = items.filter { !$0.isLocked }
      let ids = Set(removed.map(\.id))
      project.change(name(of: command, for: removed)) { project in
        project.items.removeAll { ids.contains($0.id) }
      }
      editor.selection.subtract(ids)
    }
  }

  /// `name(of:for:)` is what the user reads after "Undo".
  ///
  /// - Parameters:
  ///   - command: `ItemCommand`. What was done.
  ///   - items: `[OverlayItem]`. The items that were changed.
  /// - Returns: `LocalizedStringResource`. With the name of the item if it is only one.
  private func name(
    of command: ItemCommand, for items: [OverlayItem]
  ) -> LocalizedStringResource {
    let count = items.count
    let only = count == 1 ? items.first.map { String(localized: $0.template.name) } : nil
    return switch command {
    case .duplicate: only.map { .duplicateItem(name: $0) } ?? .duplicateItems(count: count)
    case .front, .forward, .backward, .back: .reorderItems
    case .lock: only.map { .lockItem(name: $0) } ?? .lockItems(count: count)
    case .unlock: only.map { .unlockItem(name: $0) } ?? .unlockItems(count: count)
    case .hide: only.map { .hideItem(name: $0) } ?? .hideItems(count: count)
    case .showAll: command.name
    case .remove: only.map { .removeItem(name: $0) } ?? .removeItems(count: count)
    }
  }

  /// `change(_:by:_:)` changes some items, and nothing else.
  ///
  /// - Parameters:
  ///   - changed: `[OverlayItem]`. The items.
  ///   - command: `ItemCommand`. Gives the change its name.
  ///   - body: `(inout OverlayItem) -> Void`. Changes one of them.
  private func change(
    _ changed: [OverlayItem], by command: ItemCommand, _ body: (inout OverlayItem) -> Void
  ) {
    change(changed, name(of: command, for: changed), body)
  }

  /// `change(_:_:_:)` changes some items, and nothing else.
  ///
  /// - Parameters:
  ///   - changed: `[OverlayItem]`. The items.
  ///   - name: `LocalizedStringResource`. What the user reads after "Undo".
  ///   - body: `(inout OverlayItem) -> Void`. Changes one of them.
  func change(
    _ changed: [OverlayItem], _ name: LocalizedStringResource,
    _ body: (inout OverlayItem) -> Void
  ) {
    let ids = Set(changed.map(\.id))
    workspace.project.change(name) { project in
      for index in project.items.indices where ids.contains(project.items[index].id) {
        body(&project.items[index])
      }
    }
  }
}
