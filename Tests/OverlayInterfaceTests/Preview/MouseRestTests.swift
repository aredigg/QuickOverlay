// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import TestSupport
import Testing

@testable import OverlayInterface

/// `MouseRestTests` guards that the bar for playing covers the video only while it is needed.
@Suite(.timeLimit(.minutes(1))) @MainActor struct MouseRestTests {
  /// `theBarGoesWithTheMouse()` fails if the bar stays although nobody needs it, or if it vanishes
  /// under the mouse.
  ///
  /// - Throws: `any Error`. If the test takes too long.
  @Test func theBarGoesWithTheMouse() async throws {
    let clock = AlarmClock()
    let mouse = MouseRest(clock: clock)
    #expect(!mouse.isOver)
    mouse.move()
    try await clock.waitForPause()
    mouse.move()
    try await clock.ring()
    for _ in 0..<20 { await Task.yield() }
    #expect(mouse.isOver)
    try await clock.ring { !mouse.isOver }
    mouse.move()
    mouse.isNeeded = true
    try await clock.ring()
    for _ in 0..<20 { await Task.yield() }
    #expect(mouse.isOver && !clock.isSleeping)
    mouse.isNeeded = false
    try await clock.ring { !mouse.isOver }
    mouse.isNeeded = true
    mouse.leave()
    #expect(!mouse.isOver && !mouse.isNeeded)
  }
}
