// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

extension [UInt8] {
  /// `broken(using:)` damages a file in one to four places.
  ///
  /// Random bytes alone seldom find faults, because most of a file is only values. Lengths and
  /// counts are therefore replaced by extreme numbers, and parts are moved, repeated or lost.
  ///
  /// - Parameter generator: `inout SeededGenerator`. Decides what is damaged, and how.
  /// - Returns: `[UInt8]`. The damaged file. At most twice as long as before.
  public func broken(using generator: inout SeededGenerator) -> [UInt8] {
    var bytes = self
    for _ in 0..<Int.random(in: 1...4, using: &generator) where bytes.count > 16 {
      let place = Int.random(in: 0..<bytes.count - 8, using: &generator)
      let length = Int.random(in: 1...Swift.min(256, bytes.count - place), using: &generator)
      switch Int.random(in: 0..<8, using: &generator) {
      case 0: bytes[place] = .random(in: 0...255, using: &generator)
      case 1: bytes[place] ^= 1 << UInt8.random(in: 0...7, using: &generator)
      case 2, 3:
        let numbers: [UInt32] = [0, 1, 0x7F, 0xFF, 0xFFFF, 0x7FFF_FFFF, 0x8000_0000, .max]
        let number = numbers.randomElement(using: &generator) ?? 0
        let start = place / 4 * 4
        bytes.replaceSubrange(start..<start + 4, with: [UInt8].number(number))
      case 4: bytes.removeSubrange(place..<place + length)
      case 5: bytes.insert(contentsOf: bytes[place..<place + length], at: place)
      case 6:
        let source = Int.random(in: 0...bytes.count - length, using: &generator)
        bytes.replaceSubrange(place..<place + length, with: Array(bytes[source..<source + length]))
      default: bytes.removeSubrange(Int.random(in: 8..<bytes.count, using: &generator)...)
      }
    }
    return bytes
  }
}
