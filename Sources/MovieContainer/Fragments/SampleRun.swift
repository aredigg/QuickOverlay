// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import OverlayFoundation

/// `SampleRun` is a row of samples that follow each other in the file.
///
/// ## Purpose
///
/// Fragments describe their samples in such rows. Each row states only what differs from sample to
/// sample.
struct SampleRun {
  /// `count` is the number of samples.
  ///
  /// `Int`. Can be any number in a damaged file, if nothing is stated for each sample.
  let count: Int

  /// `offset` tells where the first sample is.
  ///
  /// `Int?`. Counted from the start of the data that belong to the fragment. `nil` if the row
  /// follows directly after the one before.
  let offset: Int?

  /// `damage` tells that this row does not fit with the rest.
  ///
  /// `FileError`. Names the place where it is described.
  let damage: FileError

  /// `numbers` holds what is stated for each sample.
  ///
  /// `[UInt32]`. Between zero and four numbers for each one.
  private let numbers: [UInt32]

  /// `flags` tells which numbers there are.
  ///
  /// `UInt32`. The bits 8 to 11 stand for duration, size, properties and delay, in this order.
  private let flags: UInt32

  /// `init(_:)` reads the content of the box `trun`.
  ///
  /// - Parameter content: `ByteView`. All of its bytes.
  /// - Throws: `FileError`. `damaged` if the row has fewer samples than it promises.
  init(_ content: ByteView) throws(FileError) {
    damage = content.damage()
    flags = try content.number(at: 0, as: UInt32.self)
    count = Int(try content.number(at: 4, as: UInt32.self))
    let hasOffset = flags & 1 != 0
    offset = hasOffset ? Int(try content.number(at: 8, as: Int32.self)) : nil
    numbers = try content.numbers(
      at: 8 + (hasOffset ? 4 : 0) + (flags & 4 != 0 ? 4 : 0),
      count: count * (flags & 0xF00).nonzeroBitCount, as: UInt32.self)
  }

  /// `samples(defaults:)` gives all samples.
  ///
  /// - Parameter defaults: `SampleDefaults`. What applies if the row does not state it.
  /// - Returns: `[(duration: UInt32, size: Int, delay: UInt32)]`. One entry for each sample. Check
  ///   the count before, because a damaged file can promise more samples than fit in the memory.
  func samples(defaults: SampleDefaults) -> [(duration: UInt32, size: Int, delay: UInt32)] {
    let width = (flags & 0xF00).nonzeroBitCount
    let (duration, size, delay) = (column(0x100), column(0x200), column(0x800))
    return (0..<count).map { index in
      let row = index * width
      return (
        duration.map { numbers[row + $0] } ?? defaults.duration,
        Int(size.map { numbers[row + $0] } ?? defaults.size),
        delay.map { numbers[row + $0] } ?? 0
      )
    }
  }

  /// `times(defaults:)` tells how long the row is.
  ///
  /// A row that states no times for its samples is only multiplied. Sound without compression has
  /// millions of samples, but is always written like this.
  ///
  /// - Parameter defaults: `SampleDefaults`. What applies if the row does not state it.
  /// - Returns: `(length: Int128, end: Int128)`. How long it takes to decode the row, and when its
  ///   last picture has been shown. Both are counted from its start.
  func times(defaults: SampleDefaults) -> (length: Int128, end: Int128) {
    guard flags & 0x900 != 0 else {
      let length = Int128(count) * Int128(defaults.duration)
      return (length, length)
    }
    var (length, end) = (Int128(0), Int128(0))
    for sample in samples(defaults: defaults) {
      let shown = length + Int128(Int32(bitPattern: sample.delay))
      length += Int128(sample.duration)
      end = max(end, shown + Int128(sample.duration))
    }
    return (length, end)
  }

  /// `add(to:defaults:)` counts how long the samples are.
  ///
  /// - Parameters:
  ///   - rhythm: `inout Rhythm`. Gets the length of every sample.
  ///   - defaults: `SampleDefaults`. What applies if the row does not state it.
  func add(to rhythm: inout Rhythm, defaults: SampleDefaults) {
    guard let duration = column(0x100) else {
      rhythm.add(count, duration: defaults.duration)
      return
    }
    let width = (flags & 0xF00).nonzeroBitCount
    for place in stride(from: duration, to: numbers.count, by: width) {
      rhythm.add(1, duration: numbers[place])
    }
  }

  /// `size(defaults:)` tells how many bytes all samples have together.
  ///
  /// A row in which all samples have the same size is only multiplied too.
  ///
  /// - Parameter defaults: `SampleDefaults`. What applies if the row does not state it.
  /// - Returns: `Int128`. More than any file has, if the row is damaged.
  func size(defaults: SampleDefaults) -> Int128 {
    guard flags & 0x200 != 0 else { return Int128(count) * Int128(defaults.size) }
    return samples(defaults: defaults).reduce(0) { $0 + Int128($1.size) }
  }

  /// `column(_:)` finds one of the numbers that are stated for each sample.
  ///
  /// - Parameter flag: `UInt32`. The bit that stands for this number.
  /// - Returns: `Int?`. How many numbers are before it. `nil` if it is not stated.
  private func column(_ flag: UInt32) -> Int? {
    flags & flag == 0 ? nil : (flags & 0xF00 & (flag - 1)).nonzeroBitCount
  }
}
