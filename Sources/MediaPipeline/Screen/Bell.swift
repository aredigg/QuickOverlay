// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Dispatch
import OverlayFoundation
import Synchronization

/// `Bell` wakes the drawing thread when there is something new to see.
///
/// ## Purpose
///
/// If nothing changes, the drawing thread rests, so that the Mac saves power. Whoever has something
/// new changes it first, and rings then. The interface, the player and the drawing use different
/// threads, and none of them waits for another.
final class Bell: Sendable {
  /// `State` is what all threads share.
  ///
  /// ## Purpose
  ///
  /// Both must change together. Otherwise, the drawing thread could go to rest just when something
  /// new comes.
  private struct State {
    /// `count` is how often the bell has rung.
    ///
    /// `Int`. Grows from 0.
    var count = 0

    /// `isResting` tells if the drawing thread must be woken.
    ///
    /// `Bool`. `false` as long as it looks by itself.
    var isResting = false
  }

  /// `state` is what all threads share.
  ///
  /// `Mutex<State>`. It is never held for longer than some billionths of a second.
  private let state = Mutex(State())

  /// `alarm` wakes the drawing thread.
  ///
  /// `DispatchSemaphore`. It gets exactly one signal for each rest.
  private let alarm = DispatchSemaphore(value: 0)

  /// `count` is how often the bell has rung.
  ///
  /// `Int`. The drawing thread reads this before it looks at anything else. So it knows afterwards
  /// if it has missed something.
  var count: Int { state.withLock { $0.count } }

  /// `ring()` tells that there is something new.
  func ring() {
    let isResting = state.withLock { state in
      state.count += 1
      defer { state.isResting = false }
      return state.isResting
    }
    if isResting { alarm.signal() }
  }

  /// `wait(after:atMost:)` rests until there is something new, or until the time is over.
  ///
  /// Only one thread may do this. It cannot do anything else meanwhile.
  ///
  /// - Parameters:
  ///   - known: `Int`. How often the bell had rung when the thread last looked. If it has rung
  ///     again since, there is no rest.
  ///   - limit: `Duration?`. How long the rest lasts if there is nothing new. It has no end if this
  ///     is left out.
  /// - Returns: `Bool`. `false` if there is nothing new.
  func wait(after known: Int, atMost limit: Duration? = nil) -> Bool {
    let isResting = state.withLock { state in
      state.isResting = state.count == known
      return state.isResting
    }
    guard isResting, !alarm.wait(atMost: limit) else { return true }
    let isRung = state.withLock { state in
      defer { state.isResting = false }
      return !state.isResting
    }
    if isRung { alarm.wait() }
    return isRung
  }
}
