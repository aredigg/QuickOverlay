// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import OverlayModel
import SwiftUI

/// `TitleSetting` changes the name that stands on an item.
///
/// ## Purpose
///
/// The user can write something shorter, or another language, or nothing at all.
struct TitleSetting: View {
  /// `items` are the selected items.
  ///
  /// `ItemSelection`. All of them get the same name.
  private let items: ItemSelection

  /// `text` is what the user writes.
  ///
  /// `String`. The items get it when the user is done, so that this is one change.
  @State private var text: String

  /// `isWriting` tells if the user is not done.
  ///
  /// `Bool`. `false` as soon as another part of the window gets the keys.
  @FocusState private var isWriting: Bool

  /// `init(of:)` creates the setting.
  ///
  /// - Parameter items: `ItemSelection`. The selected items.
  init(of items: ItemSelection) {
    self.items = items
    text = items.shared(\.settings.title)?.flatMap(\.self) ?? ""
  }

  /// `body` is a switch, and a field for the text if there is a name.
  ///
  /// `some View`. The field shows the usual name until the user writes another one.
  var body: some View {
    let title = items.shared(\.settings.title)
    let isShown = title.map { $0 != "" } ?? true
    Toggle(
      .showName,
      isOn: Binding(get: { isShown }, set: { items.set(\.title, to: $0 ? nil : "", .changeTitle) }))
    if isShown {
      TextField(
        .title, text: $text,
        prompt: Text(title == nil ? .mixed : items.items.first?.measure.name ?? .title)
      )
      .focused($isWriting)
      .onSubmit(save)
      .onChange(of: isWriting) { if !isWriting { save() } }
      .onDisappear(perform: save)
      .onChange(of: title) { text = title?.flatMap(\.self) ?? "" }
    }
  }

  /// `save()` gives the items the name that the user has written.
  ///
  /// Nothing happens if it is the old one. An empty field brings back the usual name.
  private func save() {
    let title = items.shared(\.settings.title)
    guard text != title?.flatMap(\.self) ?? "" else { return }
    items.set(\.title, to: text.isEmpty ? nil : text, .changeTitle)
  }
}
