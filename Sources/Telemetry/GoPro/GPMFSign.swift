// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

/// `GPMFSign` is one sign in a packed recording, and what it means.
///
/// ## Purpose
///
/// Some cameras do not write every reading, but only how much it differs from the one before. Small
/// differences are frequent and have short signs, large ones are rare and have long signs. The list
/// of signs is from GoPro's own programs, see `Notices.md`.
struct GPMFSign: Sendable {
  /// `Meaning` tells what to do with a sign.
  ///
  /// ## Purpose
  ///
  /// Names the four things that a sign can say, so that nobody has to know the bits.
  enum Meaning: Sendable, Equatable {
    /// `unchanged(_:)` means that some readings are the same as the one before them.
    ///
    /// `Int16`. How many.
    case unchanged(Int16)

    /// `changed(_:)` means that the next reading differs by some steps.
    ///
    /// `Int16`. How many steps. Negative if the value becomes smaller.
    case changed(Int16)

    /// `written` means that the next reading differs so much that the difference follows as an
    /// ordinary number.
    case written

    /// `end` means that all other readings are the same as the last one.
    case end
  }

  /// `length` is how many bits the sign has.
  ///
  /// `Int8`. From 1 to 16.
  let length: Int8

  /// `meaning` tells what to do.
  ///
  /// `Meaning`. It is about the readings after the last one that is known.
  let meaning: Meaning

  /// `next(in:)` finds the sign at the start of some bits.
  ///
  /// - Parameter bits: `UInt16`. The next 16 bits of a packed recording. The sign can be shorter.
  /// - Returns: `GPMFSign`. There is one for all possible bits.
  static func next(in bits: UInt16) -> GPMFSign {
    table[Int(bits)]
  }

  /// `table` holds the right sign for all possible 16 bits.
  ///
  /// `[GPMFSign]`. No sign is the start of another one, and together they leave no gap. So each one
  /// fills as many places as there are ways to continue it.
  private static let table: [GPMFSign] = {
    let steps = changes.enumerated().flatMap { index, bits in
      [(bits + "0", Meaning.changed(Int16(index + 1))), (bits + "1", .changed(-Int16(index + 1)))]
    }
    return (steps + others).sorted { $0.0 < $1.0 }.flatMap { bits, meaning in
      let sign = GPMFSign(length: Int8(bits.utf8.count), meaning: meaning)
      return repeatElement(sign, count: 1 << (16 - bits.utf8.count))
    }
  }()

  /// `changes` are the signs for differences of 1, 2, 3 and so on.
  ///
  /// `[String]`. One more bit follows: `0` if the value becomes larger, and `1` if it becomes
  /// smaller.
  private static let changes = [
    "10", "1100", "11011", "11101", "110100", "110101", "111110", "1110000", "1110011", "1111000",
    "1111001", "1111011", "11100100", "11100101", "11110100", "111000101", "111000110",
    "111101010", "1110001000", "1110001110", "1111010110", "1111111100", "11100010010",
    "11100011111", "11110101110", "111000100111", "111000111101", "111101011111", "1110001001101",
    "1110001111001", "1111010111101", "11100010011000", "11100011110000", "11110101111000",
    "11110101111001", "111000100110010", "111000100110011", "111000111100011",
  ]

  /// `others` are the signs for everything but small differences.
  ///
  /// `[(String, Meaning)]`. The bits, and what they mean.
  private static let others: [(String, Meaning)] = [
    ("0", .unchanged(1)), ("1111110", .unchanged(16)), ("11111110", .unchanged(32)),
    ("111111111", .unchanged(64)), ("1111111101", .unchanged(128)),
    ("1110001111000100", .written), ("1110001111000101", .end),
  ]
}
