// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import SwiftUI

/// `FactList` shows facts below each other.
///
/// ## Purpose
///
/// Gives all fields the same look. Every value can be selected and copied.
struct FactList: View {
  /// `facts` are the lines.
  ///
  /// `[Fact]`. From top to bottom.
  private let facts: [Fact]

  /// `init(_:)` creates the list.
  ///
  /// - Parameter facts: `[Fact]`. From top to bottom.
  init(_ facts: [Fact]) {
    self.facts = facts
  }

  /// `body` has the names at the left and the values at the right.
  ///
  /// `some View`. A note stands below both.
  var body: some View {
    ForEach(facts.indices, id: \.self) { index in
      let fact = facts[index]
      VStack(alignment: .leading, spacing: 2) {
        LabeledContent {
          Text(verbatim: fact.value).textSelection(.enabled)
        } label: {
          Text(verbatim: fact.name)
        }
        if let note = fact.note {
          Text(verbatim: note).font(.caption).foregroundStyle(.secondary)
        }
      }
      .accessibilityElement(children: .combine)
    }
  }
}
