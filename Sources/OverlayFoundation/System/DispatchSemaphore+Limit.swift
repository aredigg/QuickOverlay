// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

public import Dispatch

/// This extension lets a thread rest for a limited time.
extension DispatchSemaphore {
  /// `wait(atMost:)` holds up the thread until there is a signal, or until the time is over.
  ///
  /// This is only for a thread that does nothing else. Tasks in Swift share their threads, so they
  /// would hold up each other.
  ///
  /// - Parameter limit: `Duration?`. The longest time. `nil` if there is no limit.
  /// - Returns: `Bool`. `false` if there was no signal.
  public func wait(atMost limit: Duration?) -> Bool {
    wait(timeout: limit.map { .now() + $0 / .seconds(1) } ?? .distantFuture) == .success
  }
}
