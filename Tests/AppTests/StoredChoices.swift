// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation

/// `StoredChoices` is what the app remembers about its windows.
///
/// ## Purpose
///
/// The tests run inside the real app, so they change what it remembers for the user. This puts it
/// back.
struct StoredChoices {
  /// `windowNames` are the names under which the choices about windows are stored.
  ///
  /// `[String]`. In the settings of the app.
  private static let windowNames = [
    "isInformationShown", "isTimelineShown", "listWidth", "informationWidth", "recordingsHeight",
    "areGuidesShown",
  ]

  /// `names` are the names of the choices that the test changes.
  ///
  /// `[String]`. Others are left alone, because another test may be changing them.
  private let names: [String]

  /// `values` are the choices before the test.
  ///
  /// `[String: Any]`. Those that the user has never made are missing.
  private let values: [String: Any]

  /// `init(named:)` notes the present choices.
  ///
  /// - Parameter names: `[String]`. Those that the test changes.
  init(named names: [String] = windowNames) {
    self.names = names
    values = UserDefaults.standard.dictionaryRepresentation().filter { names.contains($0.key) }
  }

  /// `restore()` puts all choices back.
  func restore() {
    for name in names { UserDefaults.standard.set(values[name], forKey: name) }
  }
}
