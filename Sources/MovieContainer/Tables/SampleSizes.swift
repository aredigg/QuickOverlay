// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import OverlayFoundation

/// `SampleSizes` tells how many bytes each sample of a track has.
///
/// ## Purpose
///
/// Files store the sizes in three ways, to save space. The rest of the code sees only one.
struct SampleSizes {
  /// `count` is the number of samples.
  ///
  /// `Int`. At most ten million.
  let count: Int

  /// `common` is the size that all samples have.
  ///
  /// `Int`. Zero if they differ.
  private let common: Int

  /// `sizes` holds a size for each sample.
  ///
  /// `[UInt32]`. Empty if all are equal.
  private let sizes: [UInt32]

  /// `largestCount` is the number of samples from which on a track is refused.
  ///
  /// `Int`. Two days of video with 60 pictures per second have as many. This limits the memory that
  /// a damaged file can use, and no sum of times can become too large.
  static let largestCount = 10_000_000

  /// `init(_:)` reads the content of the box `stsz` or `stz2`.
  ///
  /// - Parameter box: `Box`. One of these two. `stz2` stores small sizes with fewer bits.
  /// - Throws: `FileError`. `damaged` if it is shorter than it says, or has too many samples.
  init(_ box: Box) throws(FileError) {
    let table = box.content
    count = Int(try table.number(at: 8, as: UInt32.self))
    guard count <= Self.largestCount else { throw table.damage(at: 8) }
    common = box.type == "stsz" ? Int(try table.number(at: 4, as: UInt32.self)) : 0
    guard common == 0 else {
      sizes = []
      return
    }
    switch box.type == "stsz" ? 32 : try table.number(at: 7, as: UInt8.self) {
    case 32: sizes = try table.numbers(at: 12, count: count, as: UInt32.self)
    case 16: sizes = try table.numbers(at: 12, count: count, as: UInt16.self).map(UInt32.init)
    case 8: sizes = try table.numbers(at: 12, count: count, as: UInt8.self).map(UInt32.init)
    case 4:
      let pairs = try table.numbers(at: 12, count: (count + 1) / 2, as: UInt8.self)
      sizes = pairs.flatMap { [UInt32($0 >> 4), UInt32($0 & 15)] }
    default: throw table.damage(at: 7)
    }
  }

  /// `subscript(_:)` gives the size of one sample.
  ///
  /// - Parameter index: `Int`. The number of the sample. The first one has the number 0.
  /// - Returns: `Int`. In bytes.
  subscript(index: Int) -> Int {
    common > 0 ? common : Int(sizes[index])
  }
}
