// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import AppKit

/// `TestKey` is a key on the keyboard.
///
/// ## Purpose
///
/// macOS treats arrow keys and similar ones differently from letters. So tests must describe each
/// key as a real keyboard does.
struct TestKey {
  /// `delete` deletes what is selected.
  ///
  /// `TestKey`. The key above the return key.
  static let delete = TestKey(text: "\u{7F}", code: 51)

  /// `enter` confirms something.
  ///
  /// `TestKey`. The Return key.
  static let enter = TestKey(text: "\r", code: 36)

  /// `escape` gives something up.
  ///
  /// `TestKey`. The key at the top left.
  static let escape = TestKey(text: "\u{1B}", code: 53)

  /// `space` is the long key.
  ///
  /// `TestKey`. Writes a space.
  static let space = TestKey(text: " ", code: 49)

  /// `j` is a letter.
  ///
  /// `TestKey`. Without any other key held down.
  static let j = TestKey(text: "j", code: 38)

  /// `k` is a letter.
  ///
  /// `TestKey`. Without any other key held down.
  static let k = TestKey(text: "k", code: 40)

  /// `l` is a letter.
  ///
  /// `TestKey`. Without any other key held down.
  static let l = TestKey(text: "l", code: 37)

  /// `i` marks the start of a part.
  ///
  /// `TestKey`. A letter.
  static let i = TestKey(text: "i", code: 34)

  /// `o` marks the end of a part.
  ///
  /// `TestKey`. A letter.
  static let o = TestKey(text: "o", code: 31)

  /// `left` is an arrow.
  ///
  /// `TestKey`. The one that points to the left.
  static let left = TestKey(.leftArrow, code: 123, flags: [.function, .numericPad])

  /// `right` is an arrow.
  ///
  /// `TestKey`. The one that points to the right.
  static let right = TestKey(.rightArrow, code: 124, flags: [.function, .numericPad])

  /// `up` is an arrow.
  ///
  /// `TestKey`. The one that points up.
  static let up = TestKey(.upArrow, code: 126, flags: [.function, .numericPad])

  /// `down` goes to what is below.
  ///
  /// `TestKey`. The arrow down.
  static let down = TestKey(.downArrow, code: 125, flags: [.function, .numericPad])

  /// `commandRight` is an arrow that means something else than usual.
  ///
  /// `TestKey`. The one that points to the right, with the command key held down.
  static let commandRight = TestKey(
    .rightArrow, code: 124, flags: [.function, .numericPad, .command])

  /// `home` goes to the beginning.
  ///
  /// `TestKey`. Small keyboards have it on the left arrow.
  static let home = TestKey(.home, code: 115, flags: .function)

  /// `end` goes to the end.
  ///
  /// `TestKey`. Small keyboards have it on the right arrow.
  static let end = TestKey(.end, code: 119, flags: .function)

  /// `text` is what the key writes.
  ///
  /// `String`. macOS also has a character for each arrow.
  let text: String

  /// `code` is the place on the keyboard.
  ///
  /// `UInt16`. The same for all languages.
  let code: UInt16

  /// `flags` tell what kind of key it is.
  ///
  /// `NSEvent.ModifierFlags`. Empty for letters.
  let flags: NSEvent.ModifierFlags

  /// `init(text:code:)` describes a key that writes something.
  ///
  /// - Parameters:
  ///   - text: `String`. What it writes.
  ///   - code: `UInt16`. Its place on the keyboard.
  init(text: String, code: UInt16) {
    (self.text, self.code, flags) = (text, code, [])
  }

  /// `init(_:code:flags:)` describes a key that writes nothing.
  ///
  /// - Parameters:
  ///   - key: `NSEvent.SpecialKey`. The key.
  ///   - code: `UInt16`. Its place on the keyboard.
  ///   - flags: `NSEvent.ModifierFlags`. What kind of key it is.
  init(_ key: NSEvent.SpecialKey, code: UInt16, flags: NSEvent.ModifierFlags) {
    (text, self.code, self.flags) = (String(key.unicodeScalar), code, flags)
  }
}
