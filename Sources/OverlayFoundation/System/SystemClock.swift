// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Darwin

/// `SystemClock` is the clock of the Mac.
///
/// ## Purpose
///
/// The clock that the app uses. Only tests use another one.
public struct SystemClock: WallClock {
  /// `init()` creates a clock.
  public init() {}

  /// `now` is the date and the time of day that the Mac shows.
  ///
  /// `ClockTime`. In whole microseconds, which is as fine as the Mac counts.
  public var now: ClockTime {
    ClockTime(nanoseconds: Int64(clamping: clock_gettime_nsec_np(CLOCK_REALTIME)))
  }
}
