// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

/// `RecentValues` keeps values that took time to make, as long as they are used.
///
/// ## Purpose
///
/// The same texts and letters are drawn in frame after frame, so they are made once and kept.
/// Others are never seen again, such as the hundredths of a stopwatch. They would fill the memory
/// during a long recording if nothing removed them.
///
/// Values move through two halves. A value that is used goes to the new half. When that is full,
/// the old half is thrown away, and the new half takes its place. This is much faster than keeping
/// track of when each value was used.
public struct RecentValues<Key: Hashable, Value> {
  /// `limit` is how much one half can hold.
  ///
  /// `Int`. In the same unit as ``cost``.
  @usableFromInline let limit: Int

  /// `cost` tells how much of the limit a value takes.
  ///
  /// `(Value) -> Int`. 1 for each value, unless their size matters.
  @usableFromInline let cost: (Value) -> Int

  /// `used` is how much the new half holds.
  ///
  /// `Int`. Not more than ``limit``, unless a single value is larger than that.
  @usableFromInline var used = 0

  /// `recent` holds the values that were used last.
  ///
  /// `[Key: Value]`. The new half.
  @usableFromInline var recent: [Key: Value] = [:]

  /// `older` holds values that are thrown away soon, unless they are used again.
  ///
  /// `[Key: Value]`. The old half.
  @usableFromInline var older: [Key: Value] = [:]

  /// `init(limit:cost:)` creates an empty storage.
  ///
  /// - Parameters:
  ///   - limit: `Int`. How many different values are surely kept after their last use. At most
  ///     twice as many are in memory. The last one is always kept.
  ///   - cost: `(Value) -> Int`. How much each value counts. Can be its size in bytes, and the
  ///     limit is then in bytes as well. Every value counts as 1 if this is left out.
  public init(limit: Int, cost: @escaping (Value) -> Int = { _ in 1 }) {
    self.limit = limit
    self.cost = cost
  }

  /// `value(for:orMake:)` finds a value, or makes and keeps it.
  ///
  /// Takes much longer if the value has to be made.
  ///
  /// - Parameters:
  ///   - key: `Key`. What the value belongs to.
  ///   - make: `() throws(Failure) -> Value`. Makes the value if it is not here.
  /// - Returns: `Value`. The value for `key`.
  /// - Throws: `Failure`. If the value cannot be made. Nothing is kept then.
  @inlinable
  public mutating func value<Failure>(
    for key: Key, orMake make: () throws(Failure) -> Value
  ) throws(Failure) -> Value {
    if let value = recent[key] { return value }
    let value = if let kept = older.removeValue(forKey: key) { kept } else { try make() }
    let cost = cost(value)
    if used + cost > limit {
      older = recent
      recent = [:]
      used = 0
    }
    recent[key] = value
    used += cost
    return value
  }
}
