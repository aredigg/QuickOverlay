// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import OverlayModel
import SwiftUI

/// `FontList` shows all fonts that can be used.
///
/// ## Purpose
///
/// Each name is written in its own font. The arrow keys go from one to the next, and the video
/// shows it at once.
struct FontList: View {
  /// `chosen` is the font that is used now.
  ///
  /// `String?`. Empty for the font of macOS. `nil` if the items differ, so that none is marked.
  let chosen: String?

  /// `choose` changes the items.
  ///
  /// `(String?) -> Void`. Gets the name of the font. `nil` for the font of macOS.
  let choose: (String?) -> Void

  /// `fonts` are all fonts.
  ///
  /// `[FontFamily]`. Empty for a moment until the list is ready.
  @State private var fonts: [FontFamily] = []

  /// `text` is what the user looks for.
  ///
  /// `String`. A part of the name.
  @State private var text = ""

  /// `body` is a field to search, and the list.
  ///
  /// `some View`. Begins with the font of macOS, and scrolls to the one that is used.
  var body: some View {
    VStack(spacing: 0) {
      TextField(.searchFonts, text: $text).textFieldStyle(.roundedBorder).padding(10)
      ScrollViewReader { list in
        List(
          selection: Binding(
            get: { chosen }, set: { $0.map { choose($0.isEmpty ? nil : $0) } })
        ) {
          if text.isEmpty { Text(.systemFont).tag("").listRowSeparator(.hidden) }
          ForEach(fonts.filter { text.isEmpty || $0.name.localizedStandardContains(text) }) {
            Text(verbatim: $0.name).font(.custom($0.name, size: 15)).lineLimit(1).tag($0.name)
              .listRowSeparator(.hidden)
          }
        }
        .task { fonts = await FontFamily.installed() }
        .onChange(of: fonts) { list.scrollTo(chosen, anchor: .center) }
      }
    }
    .frame(width: 260, height: 380)
  }
}
