// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import OverlayModel
import SwiftUI

/// `FontSetting` chooses the font of the selected items.
///
/// ## Purpose
///
/// A Mac has more than a hundred fonts, and nobody knows all their names. So the list shows each of
/// them in its own look.
struct FontSetting: View {
  /// `items` are the selected items.
  ///
  /// `ItemSelection`. All of them get the same font.
  private let items: ItemSelection

  /// `isOpen` tells if the list is open.
  ///
  /// `Bool`. It stays open when a font is chosen, so that the user can try others.
  @State private var isOpen = false

  /// `init(of:)` creates the setting.
  ///
  /// - Parameter items: `ItemSelection`. The selected items.
  init(of items: ItemSelection) {
    self.items = items
  }

  /// `body` is a button with the name of the font.
  ///
  /// `some View`. Opens the list beside the panel.
  var body: some View {
    let font = items.shared(\.settings.font)
    LabeledContent(.font) {
      Button {
        isOpen = true
      } label: {
        name(of: font).lineLimit(1)
      }
      .popover(isPresented: $isOpen, arrowEdge: .leading) {
        FontList(chosen: font.map { $0 ?? "" }) { items.set(\.font, to: $0, .changeFont) }
      }
    }
  }

  /// `name(of:)` is what stands on the button.
  ///
  /// - Parameter font: `String??`. The font. `nil` if the items differ.
  /// - Returns: `Text`. In its own look. It says so if the font is missing on this Mac.
  private func name(of font: String??) -> Text {
    guard let font else { return Text(.mixed) }
    guard let font else { return Text(.systemFont) }
    guard FontFamily(font) != nil else { return Text(.missingFont(name: font)) }
    return Text(verbatim: font).font(.custom(font, size: 13))
  }
}
