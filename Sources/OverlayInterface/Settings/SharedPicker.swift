// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import SwiftUI

/// `SharedPicker` lets the user choose one of several values for all selected items.
///
/// The type parameter `Value` is what is chosen.
///
/// ## Purpose
///
/// The selected items can differ. Apple's own picker has no name for that, and would choose
/// something by itself.
struct SharedPicker<Value: Hashable>: View {
  /// `title` is what is chosen.
  ///
  /// `LocalizedStringResource`. Such as "Unit".
  let title: LocalizedStringResource

  /// `value` is the present choice.
  ///
  /// `Value?`. `nil` if the items differ.
  let value: Value?

  /// `choices` are all values and their names.
  ///
  /// `[(value: Value, name: String)]`. From top to bottom.
  let choices: [(value: Value, name: String)]

  /// `choose` changes the items.
  ///
  /// `(Value) -> Void`. Gets the new value.
  let choose: (Value) -> Void

  /// `body` is the menu with the choices.
  ///
  /// `some View`. It says "Mixed" as long as the items differ.
  var body: some View {
    Picker(title, selection: Binding(get: { value }, set: { $0.map(choose) })) {
      if value == nil { Text(.mixed).tag(Value?.none) }
      ForEach(choices, id: \.value) { Text($0.name).tag(Value?.some($0.value)) }
    }
  }
}
