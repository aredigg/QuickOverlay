// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

/// `SettingValue` is what was chosen for a setting.
///
/// ## Purpose
///
/// Keeps numbers and switches apart from words, so that each one can be shown correctly.
public enum SettingValue: Hashable, Sendable {
  /// `text(_:)` is a word from the maker of the camera.
  ///
  /// `String`. Never empty. Not translated.
  case text(String)

  /// `number(_:)` is a number.
  ///
  /// `Double`. In standard units, such as radians.
  case number(Double)

  /// `state(_:)` is a switch.
  ///
  /// `Bool`. `true` if it was on.
  case state(Bool)
}
