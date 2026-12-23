// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

extension Collection<UInt64> {
  /// `number(ranked:)` finds the number that would be at a place if all were in order.
  ///
  /// The numbers are divided into 2048 groups by size, and only the group with the answer is
  /// divided again. This takes about a millisecond with one million numbers, against 60 for
  /// putting them in order. At most six rounds are needed, so no file can make it slow.
  ///
  /// - Parameter rank: `Int`. The place, counted from 0 for the smallest number. It must exist.
  /// - Returns: `UInt64`. The number at that place. The largest possible one if there are none.
  func number(ranked rank: Int) -> UInt64 {
    let (low, high) = reduce((.max, .min)) { (Swift.min($0.0, $1), Swift.max($0.1, $1)) }
    guard low < high else { return low }
    let shift = Swift.max(0, 53 - (high - low).leadingZeroBitCount)
    var counts = [Int](repeating: 0, count: 2048)
    for number in self { counts[Int((number - low) >> shift)] += 1 }
    var rest = rank
    var group = 0
    while rest >= counts[group] {
      rest -= counts[group]
      group += 1
    }
    return filter { Int(($0 - low) >> shift) == group }.number(ranked: rest)
  }
}
