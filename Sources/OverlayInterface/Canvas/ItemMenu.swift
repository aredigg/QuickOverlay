// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import OverlayModel
import SwiftUI

/// `ItemMenu` is what opens when the user clicks the video with the right button.
///
/// ## Purpose
///
/// The commands for an item are where the mouse is. It has only those that can be used, as in every
/// Mac app.
struct ItemMenu: View {
  /// `items` are the items that the commands are for.
  ///
  /// `ItemSelection`. Empty if there is none below the mouse.
  private let items: ItemSelection

  /// `init(_:in:)` creates the menu.
  ///
  /// - Parameters:
  ///   - ids: `Set<OverlayItem.ID>`. Stands for the items.
  ///   - workspace: `ProjectWorkspace`. Holds the project.
  init(_ ids: Set<OverlayItem.ID>, in workspace: ProjectWorkspace) {
    items = ItemSelection(ids, in: workspace)
  }

  /// `body` is the commands.
  ///
  /// `some View`. The one that removes something is the last one.
  var body: some View {
    ForEach(ItemCommand.allCases.filter(items.canPerform), id: \.self) { command in
      if command == .remove { Divider() }
      Button(command.name, systemImage: command.symbol) { items.perform(command) }
    }
  }
}
