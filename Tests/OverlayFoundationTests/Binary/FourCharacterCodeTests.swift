// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import OverlayFoundation
import Testing

/// `FourCharacterCodeTests` guards the names that camera files use for everything they hold.
@Suite struct FourCharacterCodeTests {
  /// `codesAreFoundInFiles()` fails if a code in our own code does not equal the bytes in a file.
  @Test func codesAreFoundInFiles() throws {
    let file = ByteView([0x67, 0x70, 0x6D, 0x64, 0xA9, 0x78, 0x79, 0x7A])
    #expect(try file.code(at: 0) == "gpmd")
    #expect(try file.code(at: 4) == "©xyz")
    #expect(throws: FileError.damaged(position: 5)) { try file.code(at: 5) }
  }

  /// `codesCanBeShown(_:as:)` fails if an unknown stream has a name that cannot be read or told
  /// apart from others.
  ///
  /// - Parameters:
  ///   - number: `UInt32`. The code in a file.
  ///   - text: `String`. What the user sees.
  @Test(arguments: [
    (0x4750_5335, "GPS5"), (0xA974_6F6F, "©too"), (0x6D70_3320, "mp3 "),
    (0x0000_0001, "0x00000001"),
    (0x4142_0A43, "0x41420A43"), (0x4142_8043, "0x41428043"),
  ])
  func codesCanBeShown(_ number: UInt32, as text: String) {
    #expect(FourCharacterCode(number).description == text)
  }
}
