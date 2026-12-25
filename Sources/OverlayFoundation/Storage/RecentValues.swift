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
  /// `limit` is how many values one half can hold.
  ///
  /// `Int`. At least 1.
  @usableFromInline let limit: Int

  /// `recent` holds the values that were used last.
  ///
  /// `[Key: Value]`. Never more than ``limit``.
  @usableFromInline var recent: [Key: Value] = [:]

  /// `older` holds values that are thrown away soon, unless they are used again.
  ///
  /// `[Key: Value]`. Never more than ``limit``.
  @usableFromInline var older: [Key: Value] = [:]

  /// `init(limit:)` creates an empty storage.
  ///
  /// - Parameter limit: `Int`. How many different values are surely kept after their last use. At
  ///   most twice as many are in memory. Numbers below 1 count as 1.
  public init(limit: Int) {
    self.limit = max(limit, 1)
  }

  /// `value(for:orMake:)` finds a value, or makes and keeps it.
  ///
  /// Takes much longer if the value has to be made.
  ///
  /// - Parameters:
  ///   - key: `Key`. What the value belongs to.
  ///   - make: `() -> Value`. Makes the value if it is not here.
  /// - Returns: `Value`. The value for `key`.
  @inlinable
  public mutating func value(for key: Key, orMake make: () -> Value) -> Value {
    if let value = recent[key] { return value }
    let value = older.removeValue(forKey: key) ?? make()
    if recent.count >= limit {
      older = recent
      recent = [:]
    }
    recent[key] = value
    return value
  }
}
