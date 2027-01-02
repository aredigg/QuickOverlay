// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import Synchronization

/// `TestSettings` are settings that are never stored.
///
/// ## Purpose
///
/// Several tests run at the same time, and they would get the choices of each other. Nothing is
/// left behind on the disk.
final class TestSettings: UserDefaults {
  /// `texts` are the settings.
  ///
  /// `Mutex<[String: String]>`. Only texts are needed until now.
  private let texts = Mutex<[String: String]>([:])

  /// `string(forKey:)` reads a setting.
  ///
  /// - Parameter key: `String`. Its name.
  /// - Returns: `String?`. `nil` if it was never set.
  override func string(forKey key: String) -> String? { texts.withLock { $0[key] } }

  /// `set(_:forKey:)` changes a setting.
  ///
  /// - Parameters:
  ///   - value: `Any?`. The new value. Everything else than a text removes it.
  ///   - key: `String`. Its name.
  override func set(_ value: Any?, forKey key: String) {
    let text = value as? String
    texts.withLock { $0[key] = text }
  }
}
