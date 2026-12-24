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
    guard time.isNumeric, let timescale = UInt32(exactly: time.timescale) else { return nil }
    self.init(count: time.value, timescale: timescale)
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
}
