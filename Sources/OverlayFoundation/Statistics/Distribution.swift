// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

/// `Distribution` describes what is normal among many values.
///
/// ## Purpose
///
/// Recordings contain faults, such as a position on the other side of the Earth. A single one
/// ruins an ordinary average and standard deviation. The numbers here stay right as long as fewer
/// than half of the values are wrong.
///
/// Each number is calculated when it is asked for. This takes 1 to 13 milliseconds with one million
/// values, so keep the result if it is needed more than once.
public struct Distribution: Sendable {
  /// `keys` holds the values in a form that can be compared as whole numbers.
  ///
  /// `[UInt64]`. A larger value has a larger key. Not in order.
  private let keys: [UInt64]

  /// `init(_:)` collects the values.
  ///
  /// - Parameter values: `[Double]`. In any order. Those that are not numbers, or have no end, are
  ///   left out. The result is `nil` if there are no others.
  public init?(_ values: [Double]) {
    let keys = values.lazy.filter(\.isFinite).map(Self.key)
    guard !keys.isEmpty else { return nil }
    self.keys = Array(keys)
  }

  /// `median` is the value in the middle.
  ///
  /// `Double`. Half of the values are lower, and half are higher. Between the two in the middle if
  /// the number of values is even.
  public var median: Double { quantile(0.5) }

  /// `spread` is how far values normally are from the median.
  ///
  /// `Double`. The same as the standard deviation for ordinary noise, but not changed by faults. 0
  /// if more than half of the values are equal.
  public var spread: Double {
    let middle = median
    let distances = keys.map { abs(Self.value($0) - middle) }
    return (Distribution(distances)?.median ?? 0) * 1.482602218505602
  }

  /// `quantile(_:)` finds the value that a share of all values do not exceed.
  ///
  /// - Parameter share: `Double`. From 0 for the lowest value to 1 for the highest.
  /// - Returns: `Double`. Between two neighboring values if the share ends between them.
  public func quantile(_ share: Double) -> Double {
    let place = share * Double(keys.count - 1)
    let rank = Int(place)
    let value = Self.value(keys.number(ranked: rank))
    let rest = place - Double(rank)
    guard rest > 0 else { return value }
    return value.value(towards: Self.value(keys.number(ranked: rank + 1)), at: rest)
  }

  /// `key(_:)` turns a value into a whole number with the same order.
  ///
  /// - Parameter value: `Double`. Any number.
  /// - Returns: `UInt64`. Larger for larger values.
  private static func key(_ value: Double) -> UInt64 {
    let bits = value.bitPattern
    return value.sign == .minus ? ~bits : bits | 1 << 63
  }

  /// `value(_:)` turns the whole number back into the value.
  ///
  /// - Parameter key: `UInt64`. A number from `key(_:)`.
  /// - Returns: `Double`. The value that it was made from.
  private static func value(_ key: UInt64) -> Double {
    Double(bitPattern: key < 1 << 63 ? ~key : key & ~(1 << 63))
  }
}
