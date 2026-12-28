// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Synchronization

/// `AlarmClock` is a clock that only wakes somebody when a test says so.
///
/// ## Purpose
///
/// Some work is done again and again, with a pause in between. Here, a test decides when a pause
/// ends. So it knows exactly how often the work was done, no matter how busy the Mac is.
public final class AlarmClock: Clock {
  /// `Instant` is a point in time.
  ///
  /// `ContinuousClock.Instant`. The same as for the clock that the app uses.
  public typealias Instant = ContinuousClock.Instant

  /// `now` is what the clock shows.
  ///
  /// `Instant`. The time at which the clock was created. It never changes.
  public let now = ContinuousClock.now

  /// `minimumResolution` is the shortest time that the clock can show.
  ///
  /// `Duration`. A billionth of a second.
  public let minimumResolution = Duration.nanoseconds(1)

  /// `sleepers` are those who wait until they are woken.
  ///
  /// `Mutex<[CheckedContinuation<Void, Never>]>`. The one that has slept longest comes first.
  private let sleepers = Mutex<[CheckedContinuation<Void, Never>]>([])

  /// `isSleeping` tells if somebody waits.
  ///
  /// `Bool`. `false` as long as the work is done.
  public var isSleeping: Bool { sleepers.withLock { !$0.isEmpty } }

  /// `init()` creates a clock that wakes nobody by itself.
  public init() {}

  /// `sleep(until:tolerance:)` waits until the test ends the pause.
  ///
  /// - Parameters:
  ///   - deadline: `Instant`. Makes no difference.
  ///   - tolerance: `Duration?`. Makes no difference.
  public func sleep(until deadline: Instant, tolerance: Duration?) async {
    await withCheckedContinuation { sleeper in sleepers.withLock { $0.append(sleeper) } }
  }

  /// `waitForPause()` waits until the work is done that somebody does between two pauses.
  ///
  /// - Throws: `CancellationError`. If the test takes too long.
  public func waitForPause() async throws {
    while !isSleeping { try await Task.sleep(for: .milliseconds(1)) }
  }

  /// `ring()` ends a pause, as soon as there is one.
  ///
  /// - Throws: `CancellationError`. If the test takes too long.
  public func ring() async throws {
    try await waitForPause()
    sleepers.withLock { $0.removeFirst() }.resume()
  }

  /// `ring(until:)` ends one pause after the other, until something has happened.
  ///
  /// This may also happen between two pauses, and nobody has to go to sleep again afterwards. So a
  /// test that waits for it must not wait for the next pause.
  ///
  /// - Parameter isEnough: `() -> Bool`. Returns `true` as soon as it has happened.
  /// - Throws: `CancellationError`. If the test takes too long.
  public func ring(until isEnough: () -> Bool) async throws {
    while !isEnough() {
      if isSleeping { try await ring() }
      try await Task.sleep(for: .milliseconds(1))
    }
  }

  /// `ringUntilNobodySleeps()` ends one pause after the other, until the work is over.
  ///
  /// This is so if nobody has gone to sleep again for a tenth of a second.
  ///
  /// - Throws: `CancellationError`. If the work never ends.
  public func ringUntilNobodySleeps() async throws {
    var calm = 0
    while calm < 100 {
      calm = isSleeping ? 0 : calm + 1
      if isSleeping { try await ring() }
      try await Task.sleep(for: .milliseconds(1))
    }
  }
}
