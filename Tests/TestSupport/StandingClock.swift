// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Synchronization

/// `StandingClock` is a clock that only goes on when a test says so.
///
/// ## Purpose
///
/// Some things happen only after a while. With this clock, a test does not have to wait for them,
/// and the result does not depend on how busy the Mac is.
public final class StandingClock: Clock {
  /// `Instant` is a point in time.
  ///
  /// `ContinuousClock.Instant`. The same as for the clock that the app uses.
  public typealias Instant = ContinuousClock.Instant

  /// `time` is what the clock shows.
  ///
  /// `Mutex<Instant>`. At the start, it is the time at which the clock was created.
  private let time = Mutex(ContinuousClock.now)

  /// `minimumResolution` is the shortest time that the clock can show.
  ///
  /// `Duration`. A billionth of a second.
  public let minimumResolution = Duration.nanoseconds(1)

  /// `init()` creates a clock that stands still.
  public init() {}

  /// `now` is what the clock shows.
  ///
  /// `Instant`. Stays the same until the clock is moved on.
  public var now: Instant { time.withLock { $0 } }

  /// `advance(by:)` moves the clock on.
  ///
  /// - Parameter duration: `Duration`. By how much.
  public func advance(by duration: Duration) {
    time.withLock { $0 += duration }
  }

  /// `sleep(until:tolerance:)` moves the clock on, so nobody has to wait.
  ///
  /// - Parameters:
  ///   - deadline: `Instant`. What the clock shows afterwards, unless it is later already.
  ///   - tolerance: `Duration?`. Makes no difference.
  public func sleep(until deadline: Instant, tolerance: Duration?) {
    time.withLock { $0 = max($0, deadline) }
  }
}
