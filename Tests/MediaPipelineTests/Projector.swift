// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Synchronization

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
    /// `freeCount` is how many more tests can play films.
    ///
    /// `Int`. More than one player at a time also makes it harder for each of them.
    var freeCount = 8

    /// `waiting` holds the tests that must wait.
    ///
    /// `[CheckedContinuation<Void, Never>]`. The first one is the next.
    var waiting: [CheckedContinuation<Void, Never>] = []
  }

  /// `pool` is used by all tests.
  ///
  /// `Mutex<Pool>`. The tests run at the same time.
  private static let pool = Mutex(Pool())

  /// `init()` waits until a projector is free, and takes it.
  init() async {
    await withCheckedContinuation { next in
      let isFree = Self.pool.withLock { pool in
        if pool.freeCount == 0 {
          pool.waiting.append(next)
          return false
        }
        pool.freeCount -= 1
        return true
      }
      if isFree { next.resume() }
    }
  }

  /// `deinit` hands the projector to the next test.
  deinit {
    let next: CheckedContinuation<Void, Never>? = Self.pool.withLock { pool in
      if pool.waiting.isEmpty {
        pool.freeCount += 1
        return nil
      }
      return pool.waiting.removeFirst()
    }
    next?.resume()
  }
}
