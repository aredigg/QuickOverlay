// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Synchronization
import Testing

/// `Projector` is the permission to play films.
///
/// ## Purpose
///
/// A Mac can only decode some films at once. With all tests together, hardly any picture would be
/// seen in time. So only some tests can have a projector. They give it back when they end.
struct Projector: ~Copyable {
  /// `Pool` knows how many projectors are left.
  ///
  /// ## Purpose
  ///
  /// The Mac has only one set of decoders, so all tests share it.
  private struct Pool {
    /// `freeCount` is how many projectors nobody uses.
    ///
    /// `Int`. All of them at the start.
    var freeCount = Projector.totalCount

    /// `waiting` holds the tests that must wait, and how many projectors each of them needs.
    ///
    /// `[(count: Int, next: CheckedContinuation<Void, Never>)]`. The first one is the next, even if
    /// there are enough for one behind it.
    var waiting: [(count: Int, next: CheckedContinuation<Void, Never>)] = []

    /// `serve()` hands out the projectors that are free.
    ///
    /// - Returns: `[CheckedContinuation<Void, Never>]`. The tests that can start now.
    mutating func serve() -> [CheckedContinuation<Void, Never>] {
      var served: [CheckedContinuation<Void, Never>] = []
      while let first = waiting.first, first.count <= freeCount {
        freeCount -= first.count
        served.append(waiting.removeFirst().next)
      }
      return served
    }
  }

  /// `patience` is how long a test with films may take.
  ///
  /// `TimeLimitTrait.Duration`. Nearly all of them need only some seconds. But on a busy Mac, a
  /// whole minute can go by until a test gets its projector.
  static let patience = TimeLimitTrait.Duration.minutes(3)

  /// `totalCount` is how many projectors there are.
  ///
  /// `Int`. More than one player at a time also makes it harder for each of them.
  private static let totalCount = 8

  /// `pool` is used by all tests.
  ///
  /// `Mutex<Pool>`. The tests run at the same time.
  private static let pool = Mutex(Pool())

  /// `count` is how many projectors the test has.
  ///
  /// `Int`. One or all of them.
  private let count: Int

  /// `init(isAlone:)` waits until a projector is free, and takes it.
  ///
  /// - Parameter isAlone: `Bool`. `true` if no other test may play a film meanwhile.
  init(isAlone: Bool) async {
    count = isAlone ? Self.totalCount : 1
    await withCheckedContinuation { next in
      let served = Self.pool.withLock { pool in
        pool.waiting.append((count, next))
        return pool.serve()
      }
      for next in served { next.resume() }
    }
  }

  /// `deinit` hands the projector to the next test.
  deinit {
    let served = Self.pool.withLock { pool in
      pool.freeCount += count
      return pool.serve()
    }
    for next in served { next.resume() }
  }
}
