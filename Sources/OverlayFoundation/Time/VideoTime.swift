// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

public import CoreMedia

/// `VideoTimeline` names the timeline of a video.
///
/// ## Purpose
///
/// Keeps the time of a video apart from every other time. It starts with the first frame.
public enum VideoTimeline {}

/// `VideoTime` is a moment in a video.
///
/// `TimePoint`. Counted from the first frame.
public typealias VideoTime = TimePoint<VideoTimeline>

extension VideoTime {
  /// `init(_:)` reads a time in the form that video files and Apple's media frameworks use.
  ///
  /// The result is the nearest whole nanosecond, with halves rounded away from zero.
  ///
  /// - Parameter time: `CMTime`. A whole number of equal parts of a second. The result is `nil` if
  ///   it is not a number, or further away than 292 years.
  public init?(_ time: CMTime) {
    guard time.isNumeric,
      let nanoseconds = Self.convert(
        time.value, from: Int64(time.timescale), to: Self.nanosecondsPerSecond)
    else { return nil }
    self.init(nanoseconds: nanoseconds)
  }

  /// `mediaTime(timescale:)` writes the time in the form that a video file uses.
  ///
  /// A time that was read from a file comes back unchanged with the timescale of the file, up to
  /// one billion parts per second. A frame therefore never turns into its neighbor.
  ///
  /// - Parameter timescale: `CMTimeScale`. The number of parts to divide a second into.
  /// - Returns: `CMTime?`. The nearest whole part, with halves rounded away from zero. `nil` if the
  ///   timescale is not positive, or if the number of parts is too large to store.
  public func mediaTime(timescale: CMTimeScale) -> CMTime? {
    Self.convert(nanoseconds, from: Self.nanosecondsPerSecond, to: Int64(timescale))
      .map { CMTime(value: $0, timescale: timescale) }
  }

  /// `nanosecondsPerSecond` is the number of parts that this type divides a second into.
  ///
  /// `Int64`. One billion.
  private static var nanosecondsPerSecond: Int64 { 1_000_000_000 }

  /// `convert(_:from:to:)` counts the same time in parts of another size.
  ///
  /// Whole seconds and the rest are converted separately. This is exact, and faster than
  /// calculating with 128 bits.
  ///
  /// - Parameters:
  ///   - count: `Int64`. The number of parts.
  ///   - old: `Int64`. How many of these parts there are in a second. At most 2³¹.
  ///   - new: `Int64`. How many of the new parts there are in a second. At most 2³¹.
  /// - Returns: `Int64?`. The nearest number of new parts, with halves rounded away from zero.
  ///   `nil` if it is too large, or if one of the sizes is not positive.
  private static func convert(_ count: Int64, from old: Int64, to new: Int64) -> Int64? {
    guard old > 0, new > 0 else { return nil }
    let (seconds, rest) = count.quotientAndRemainder(dividingBy: old)
    let half = count < 0 ? -(old / 2) : old / 2
    let (whole, isTooLarge) = seconds.multipliedReportingOverflow(by: new)
    let (sum, isTooFar) = whole.addingReportingOverflow((rest * new + half) / old)
    return isTooLarge || isTooFar ? nil : sum
  }
}
