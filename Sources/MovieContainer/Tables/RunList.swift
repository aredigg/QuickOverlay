// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import OverlayFoundation

/// `RunList` is a table in which equal values next to each other are stored only once.
///
/// ## Purpose
///
/// Video files store the length of each sample in this way. A video with a steady frame rate needs
/// only one entry, however long it is.
struct RunList {
  /// `entries` holds the whole table.
  ///
  /// `[UInt32]`. How often a value is repeated and the value itself, in turn.
  private let entries: [UInt32]

  /// `place` is where the current entry starts.
  ///
  /// `Int`. Always even.
  private var place = 0

  /// `used` tells how often the current value was given.
  ///
  /// `UInt32`. Never more than the entry says.
  private var used: UInt32 = 0

  /// `init(_:)` reads the content of the box `stts` or `ctts`.
  ///
  /// - Parameter table: `ByteView`. The number of entries is at the fifth byte.
  /// - Throws: `FileError`. `damaged` if it is shorter than it says.
  init(_ table: ByteView) throws(FileError) {
    let count = Int(try table.number(at: 4, as: UInt32.self))
    entries = try table.numbers(at: 8, count: count * 2, as: UInt32.self)
  }

  /// `init(repeating:)` gives every sample the same value.
  ///
  /// - Parameter value: `UInt32`. The value. There are more of them than a track can have samples.
  init(repeating value: UInt32) {
    entries = [.max, value]
  }

  /// `add(to:)` counts all values at once, if they are the lengths of samples.
  ///
  /// - Parameter rhythm: `inout Rhythm`. Gets every entry of the table.
  func add(to rhythm: inout Rhythm) {
    for place in stride(from: 0, to: entries.count, by: 2) {
      rhythm.add(Int(entries[place]), duration: entries[place + 1])
    }
  }

  /// `next()` gives the value for the next sample.
  ///
  /// - Returns: `UInt32?`. `nil` after the last one.
  mutating func next() -> UInt32? {
    while place < entries.count, used == entries[place] {
      place += 2
      used = 0
    }
    guard place < entries.count else { return nil }
    used += 1
    return entries[place + 1]
  }
}
