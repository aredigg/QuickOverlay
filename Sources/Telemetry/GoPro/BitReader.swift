// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import OverlayFoundation

/// `BitReader` reads numbers that can start and end inside of a byte.
///
/// ## Purpose
///
/// Packed recordings use as few bits as possible for each number. This keeps count of the place,
/// and never reads after the end.
struct BitReader: Sendable {
  /// `bytes` is what is read.
  ///
  /// `ByteView`. The first bit is the most significant one of the first byte.
  private let bytes: ByteView

  /// `position` is the place of the next bit.
  ///
  /// `Int`. Counted from the first one.
  private var position: Int

  /// `init(_:at:)` starts to read at a place.
  ///
  /// - Parameters:
  ///   - bytes: `ByteView`. What to read.
  ///   - offset: `Int`. Where the first bit is. In bytes.
  init(_ bytes: ByteView, at offset: Int) {
    self.bytes = bytes
    position = offset * 8
  }

  /// `next()` looks at the next 16 bits without taking them.
  ///
  /// - Returns: `UInt16`. The first bit is the most significant one.
  /// - Throws: `FileError`. `damaged` if there are not so many bits.
  func next() throws(FileError) -> UInt16 {
    let (word, shift) = position.quotientAndRemainder(dividingBy: 16)
    let first = try bytes.number(at: word * 2, as: UInt16.self)
    guard shift > 0 else { return first }
    return first << shift | (try bytes.number(at: word * 2 + 2, as: UInt16.self)) >> (16 - shift)
  }

  /// `take(_:)` reads the next bits as a number.
  ///
  /// - Parameter count: `Int`. How many bits it has, from 1 to 16.
  /// - Returns: `UInt16`. The number, without a sign.
  /// - Throws: `FileError`. `damaged` if the bytes end within the next 16 bits.
  mutating func take(_ count: Int) throws(FileError) -> UInt16 {
    let bits = try next()
    position += count
    return bits >> (16 - count)
  }

  /// `skip(_:)` goes on without looking at some bits.
  ///
  /// - Parameter count: `Int`. How many.
  mutating func skip(_ count: Int) {
    position += count
  }

  /// `align()` goes on to the next place where a number of 16 bits can start.
  mutating func align() {
    position = (position + 15) / 16 * 16
  }
}
