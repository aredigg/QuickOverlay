// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import OverlayModel
import SwiftUI

/// `PlacementPicker` lets the user choose how items are placed.
///
/// ## Purpose
///
/// Stands in the toolbar, because it is needed again and again while an overlay is made.
struct PlacementPicker: View {
  /// `editor` knows the choice.
  ///
  /// `ItemEditor`. Uses it for the next item that is placed or moved.
  @Bindable private var editor: ItemEditor

  /// `init(_:)` creates the picker.
  ///
  /// - Parameter editor: `ItemEditor`. Knows the choice.
  init(_ editor: ItemEditor) {
    self.editor = editor
  }

  /// `body` is one button for each way.
  ///
  /// `some View`. With symbols, and their names in the help text and for VoiceOver.
  var body: some View {
    Picker(.placement, selection: $editor.mode) {
      ForEach(PlacementMode.allCases, id: \.self) { mode in
        Label(title: { Text(mode.name) }, icon: { Image(systemName: Self.symbol(for: mode)) })
          .help(Text(mode.name))
      }
    }
    .pickerStyle(.segmented)
  }

  /// `symbol(for:)` is the symbol of a way.
  ///
  /// - Parameter mode: `PlacementMode`. The way.
  /// - Returns: `String`. Its name among Apple's symbols.
  private static func symbol(for mode: PlacementMode) -> String {
    switch mode {
    case .free: "hand.draw"
    case .grid: "squareshape.split.3x3"
    case .position: "square.grid.3x3.topleft.filled"
    }
  }
}
