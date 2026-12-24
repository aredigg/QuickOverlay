// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

/// `FourCharacterCode` is a name of four characters, as used inside of video files.
///
/// ## Purpose
///
/// Camera files name everything in this way, such as `GPS5` for positions. As a number, a name can
/// be compared at once. In our own code it can be written as text.
public struct FourCharacterCode: Hashable, Sendable {
  /// `number` holds the four characters.
  ///
  /// `UInt32`. The first character is in the most significant byte.
  public let number: UInt32

  /// `init(_:)` uses the number from a file.
  ///
  /// - Parameter number: `UInt32`. Four characters, or anything else that a file contains.
  public init(_ number: UInt32) {
    self.number = number
  }
}

extension FourCharacterCode: ExpressibleByStringLiteral {
  /// `init(stringLiteral:)` lets us write a name as text in our own code.
  ///
  /// - Parameter text: `String`. Exactly four characters. They must be on the list that camera
  ///   files use, which is Latin-1.
  public init(stringLiteral text: String) {
    let characters = text.unicodeScalars.map(\.value)
    precondition(characters.count == 4 && characters.allSatisfy { $0 < 256 }, "Not a name: \(text)")
    self.init(characters.reduce(0) { $0 << 8 | $1 })
  }
}

extension FourCharacterCode: CustomStringConvertible {
  /// `description` is the name as text.
  ///
  /// `String`. The number in hexadecimal digits if one of the characters cannot be shown.
  public var description: String {
    let bytes = [24, 16, 8, 0].map { UInt8(truncatingIfNeeded: number >> $0) }
    let isText = bytes.allSatisfy { (0x20..<0x7F).contains($0) || $0 > 0xA0 }
    guard isText else {
      let digits = String(number, radix: 16, uppercase: true)
      return "0x" + String(repeating: "0", count: 8 - digits.count) + digits
    }
    return String(String.UnicodeScalarView(bytes.map { Unicode.Scalar($0) }))
  }
}
