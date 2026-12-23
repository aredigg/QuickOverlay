// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Dispatch
import Synchronization

/// `WaitingThreads` runs work that must wait for something slow, such as a disk.
///
/// ## Purpose
///
/// All tasks in Swift share as many threads as the Mac has processor cores. Work that waits on one
/// of them holds up the others, and when all are calculating, it does not even start. That is also
/// true for a concurrent queue. The threads here are separate from the shared ones, so work starts
/// at once, whatever else the app does.
final class WaitingThreads: Sendable {
  /// `Lane` runs one piece of work after the other.
  ///
  /// ## Purpose
  ///
  /// An actor on a serial queue always gets a thread, and hands its result directly to the caller.
  private actor Lane {
    /// `queue` provides the thread.
    ///
    /// `DispatchSerialQueue`. Has a thread only while there is work.
    private let queue = DispatchSerialQueue(label: "WaitingThreads")

    /// `unownedExecutor` makes the actor use the thread of its queue.
    ///
    /// `UnownedSerialExecutor`. Swift asks for it before each piece of work.
    nonisolated var unownedExecutor: UnownedSerialExecutor {
      unsafe queue.asUnownedSerialExecutor()
    }

    /// `run(_:)` does the work on the thread of this lane.
    ///
    /// - Parameter work: `() throws(Failure) -> Result`. May wait as long as it needs.
    /// - Returns: `Result`. What the work gives.
    /// - Throws: `Failure`. The error of the work.
    func run<Result: Sendable, Failure: Error>(
      _ work: @Sendable () throws(Failure) -> Result
    ) throws(Failure) -> Result {
      try work()
    }
  }

  /// `lanes` can all work at the same time.
  ///
  /// `[Lane]`. At least one.
  private let lanes: [Lane]

  /// `waiting` tells how busy each lane is.
  ///
  /// `Mutex<[Int]>`. The number of pieces of work that are not finished, in the order of the lanes.
  private let waiting: Mutex<[Int]>

  /// `init(count:)` prepares the threads, which start with the first work.
  ///
  /// - Parameter count: `Int`. How many pieces of work can run at the same time. At least 1.
  init(count: Int) {
    lanes = (0..<count).map { _ in Lane() }
    waiting = Mutex(Array(repeating: 0, count: count))
  }

  /// `run(_:)` does some work on the thread that has the least to do.
  ///
  /// - Parameter work: `() throws(Failure) -> Result`. May wait as long as it needs.
  /// - Returns: `Result`. What the work gives.
  /// - Throws: `Failure`. The error of the work.
  func run<Result: Sendable, Failure: Error>(
    _ work: @Sendable () throws(Failure) -> Result
  ) async throws(Failure) -> Result {
    let lane = waiting.withLock { waiting in
      let lane = waiting.indices.min { waiting[$0] < waiting[$1] } ?? 0
      waiting[lane] += 1
      return lane
    }
    defer { waiting.withLock { $0[lane] -= 1 } }
    return try await lanes[lane].run(work)
  }
}
