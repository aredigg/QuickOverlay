// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

/// `SampleTimes` holds the moments of all readings from one sensor.
///
/// ## Purpose
///
/// Finds the reading that belongs to a moment, for every value in every frame. Measurements that
/// were made at the same moments share one object, so they need the memory only once.
///
/// The recording is divided into parts of equal length. A table tells which readings are in each
/// part, so only a few of them must be compared. This takes 5 to 20 nanoseconds with one million
/// readings, against 70 without the table. It is also faster in recordings with pauses.
public struct SampleTimes: Sendable {
  /// `moments` holds the time of each reading.
  ///
  /// `[SourceTime]`. In order, and all different.
  public let moments: [SourceTime]

  /// `ruler` divides the recording into parts.
  ///
  /// `Ruler`. Has the same number of parts as `starts`, not counting its last entry.
  private let ruler: Ruler

  /// `starts` tells how many readings there are before each part.
  ///
  /// `[Int]`. One entry for each part, and a last one with the number of all readings.
  private let starts: [Int]

  /// `init(_:)` prepares the search.
  ///
  /// - Parameter moments: `[SourceTime]`. The time of each reading. The result is `nil` if they are
  ///   not in order, or if two of them are equal.
  public init?(_ moments: [SourceTime]) {
    guard zip(moments, moments.dropFirst()).allSatisfy(<) else { return nil }
    let ruler = Ruler(moments)
    var starts: [Int] = []
    starts.reserveCapacity(ruler.count + 1)
    for (index, moment) in moments.enumerated() {
      let part = ruler.part(of: moment)
      while starts.count <= part { starts.append(index) }
    }
    while starts.count <= ruler.count { starts.append(moments.count) }
    self.moments = moments
    self.ruler = ruler
    self.starts = starts
  }

  /// `index(at:)` finds the last reading that was made at or before a moment.
  ///
  /// The search halves the number of possible readings each time. It has no branches that the
  /// processor would have to guess.
  ///
  /// - Parameter moment: `SourceTime`. The moment to look for.
  /// - Returns: `Int?`. The place of the reading in `moments`. `nil` before the first one.
  public func index(at moment: SourceTime) -> Int? {
    guard let first = moments.first, let last = moments.last, moment >= first else { return nil }
    guard moment < last else { return moments.count - 1 }
    let part = ruler.part(of: moment)
    var earlier = starts[part]
    var possible = starts[part + 1] - earlier
    while possible > 0 {
      let half = (possible + 1) / 2
      earlier = moments[earlier + half - 1] <= moment ? earlier + half : earlier
      possible -= half
    }
    return earlier - 1
  }

  /// `Ruler` divides a recording into parts of equal length.
  ///
  /// ## Purpose
  ///
  /// The table and the search must agree on the part that a moment belongs to, down to the last
  /// rounding error. Both therefore use the same calculation.
  private struct Ruler {
    /// `count` is the number of parts.
    ///
    /// `Int`. At least 1.
    let count: Int

    /// `start` is where the first part starts.
    ///
    /// `Int64`. In nanoseconds.
    private let start: Int64

    /// `partsPerNanosecond` turns a length into a number of parts.
    ///
    /// `Double`. Normally much smaller than 1.
    private let partsPerNanosecond: Double

    /// `init(_:)` makes one part for every eight readings.
    ///
    /// Smaller parts need more memory, and are hardly faster.
    ///
    /// - Parameter moments: `[SourceTime]`. The time of each reading, in order.
    init(_ moments: [SourceTime]) {
      count = max(1, moments.count / 8)
      start = moments.first?.nanoseconds ?? 0
      let end = moments.last?.nanoseconds ?? 0
      partsPerNanosecond = Double(count) / Double(max(1, UInt64(bitPattern: end &- start)))
    }

    /// `part(of:)` finds the part that a moment belongs to.
    ///
    /// The distance between any two moments fits in 64 bits without a sign, also when the sign of
    /// the difference overflows.
    ///
    /// - Parameter moment: `SourceTime`. Not before the start.
    /// - Returns: `Int`. From 0 up to, but not including, `count`. Never smaller for a later moment.
    func part(of moment: SourceTime) -> Int {
      let distance = UInt64(bitPattern: moment.nanoseconds &- start)
      return min(Int(Double(distance) * partsPerNanosecond), count - 1)
    }
  }
}
