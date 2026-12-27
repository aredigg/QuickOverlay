// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Dispatch
import Testing

@testable import OverlayFoundation

/// `WaitingThreadsTests` guards that slow work does not hold up other work.
@Suite(.timeLimit(.minutes(1))) struct WaitingThreadsTests {
  /// `freeThreadsAreUsed()` fails if work has to wait behind slow work while another thread has
  /// nothing to do.
  ///
  /// The slow work can only finish in time if both pieces of quick work use the free thread.
  @Test func freeThreadsAreUsed() async {
    let threads = WaitingThreads(count: 2)
    let isDone = DispatchSemaphore(value: 0)
    let (starts, start) = AsyncStream.makeStream(of: Void.self)
    let wasInTime = await withTaskGroup { group in
      group.addTask {
        await threads.run {
          start.yield()
          return isDone.wait(timeout: .now() + 2) == .success
        }
      }
      for await _ in starts.prefix(1) {}
      await threads.run {}
      await threads.run { _ = isDone.signal() }
      return await group.allSatisfy(\.self)
    }
    #expect(wasInTime)
  }
}
