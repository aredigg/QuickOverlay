// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import OverlayModel
import SwiftUI

/// `SizeSetting` makes the selected items larger or smaller.
///
/// ## Purpose
///
/// Keeps the proportions of an item, and gives several items the same size at once.
struct SizeSetting: View {
  /// `items` are the selected items.
  ///
  /// `ItemSelection`. All of them get the same size.
  private let items: ItemSelection

  /// `init(of:)` creates the setting.
  ///
  /// - Parameter items: `ItemSelection`. The selected items.
  init(of items: ItemSelection) {
    self.items = items
  }

  /// `body` is a slider and the size in percent.
  ///
  /// `some View`. Each half of the slider is as long as the other, so 100 % is in the middle
  /// between a quarter and four times the size. However long it is moved, it is one change.
  var body: some View {
    let zoom = items.items.map(\.zoom).max() ?? 1
    LabeledContent {
      Slider(
        value: Binding(get: { log2(zoom) }, set: { items.resize(to: exp2($0)) }), in: -2...2
      ) {
        Text(.size)
      } onEditingChanged: { isEditing in
        if !isEditing { items.endResizing() }
      }
      .labelsHidden()
      Text(zoom, format: .percent.precision(.fractionLength(0))).monospacedDigit()
    } label: {
      Text(.size)
    }
    .disabled(items.isFixed)
  }
}
