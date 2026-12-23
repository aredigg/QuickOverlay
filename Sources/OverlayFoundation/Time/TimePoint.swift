// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

/// `TimePoint` is a moment on one timeline.
///
/// ## Purpose
///
/// Whole nanoseconds do not collect rounding errors in long recordings, as decimal numbers do. The
/// timeline is a part of the type, so the compiler stops code that confuses the time of a video
/// with the time of anything else.
///
/// The type parameter `Timeline` only names the timeline. No value of it is ever created.
public struct TimePoint<Timeline>: InstantProtocol {
  /// `nanoseconds` tells where on the timeline the moment is.
  ///
  /// `Int64`. Counted from the start of the timeline, and negative before it. Reaches 292 years in
  /// both directions.
  public let nanoseconds: Int64

  /// `init(nanoseconds:)` creates a moment.
  ///
  /// - Parameter nanoseconds: `Int64`. Counted from the start of the timeline. Negative before it.
  public init(nanoseconds: Int64) {
    self.nanoseconds = nanoseconds
  }

  /// `<(_:_:)` tells if one moment is before another.
  ///
  /// - Parameters:
  ///   - left: `Self`. The first moment.
  ///   - right: `Self`. The second moment.
  /// - Returns: `Bool`. `true` if `left` is earlier. `false` if they are equal.
  public static func < (left: Self, right: Self) -> Bool {
    left.nanoseconds < right.nanoseconds
  }

  /// `advanced(by:)` moves along the timeline.
  ///
  /// - Parameter duration: `Duration`. How far to move. Negative to go back.
  /// - Returns: `Self`. The nearest whole nanosecond, with halves rounded away from the
  ///   start. The first or last possible moment if the step leads beyond it.
  public func advanced(by duration: Duration) -> Self {
    let (whole, rest) = duration.attoseconds.quotientAndRemainder(dividingBy: Self.attoseconds)
    let rounding = rest.magnitude * 2 < Self.attoseconds.magnitude ? 0 : rest.signum()
    return Self(nanoseconds: Int64(clamping: Int128(nanoseconds) + whole + rounding))
  }

  /// `duration(to:)` measures the way to another moment.
  ///
  /// - Parameter other: `Self`. The moment to measure to.
  /// - Returns: `Duration`. Exact. Negative if `other` is earlier.
  public func duration(to other: Self) -> Duration {
    Duration(attoseconds: (Int128(other.nanoseconds) - Int128(nanoseconds)) * Self.attoseconds)
  }

  /// `nanosecondsPerSecond` is the number of parts that this type divides a second into.
  ///
  /// `Int64`. One billion.
  static var nanosecondsPerSecond: Int64 { 1_000_000_000 }

  /// `attoseconds` is the length of a nanosecond in the parts that `Duration` counts.
  ///
  /// `Int128`. One billion.
  private static var attoseconds: Int128 { 1_000_000_000 }
}
