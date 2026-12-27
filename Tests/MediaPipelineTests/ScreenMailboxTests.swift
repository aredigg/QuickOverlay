// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import OverlayRendering
import Testing

@testable import MediaPipeline

/// `ScreenMailboxTests` checks what the interface and the drawing thread tell each other.
@Suite(.timeLimit(.minutes(1))) struct ScreenMailboxTests {
  /// `everyChangeWakesTheThread()` fails if the interface changes something, but the drawing thread
  /// goes on resting.
  ///
  /// The old picture would stay, or none would come at all.
  ///
  /// - Throws: `any Error`. If the size is not possible.
  @Test func everyChangeWakesTheThread() throws {
    let bell = Bell()
    let mailbox = ScreenMailbox(ringing: bell)
    let size = try #require(PictureSize(width: 32, height: 18))
    mailbox.show(nil)
    #expect(bell.count == 1 && mailbox.letter.version == 1)
    mailbox.resize(to: size)
    #expect(bell.count == 2 && mailbox.letter.size == size)
    mailbox.resize(to: nil)
    #expect(bell.count == 3 && mailbox.letter.size == nil)
  }

  /// `nobodyWaitsForAClosedRecording()` fails if the interface waits for news that can never come.
  ///
  /// Each opened recording would leave something behind then.
  ///
  /// - Throws: `any Error`. If the mailbox is gone too early.
  @Test func nobodyWaitsForAClosedRecording() async throws {
    var mailbox: ScreenMailbox? = ScreenMailbox(ringing: Bell())
    let (states, changes) = try #require(mailbox.map { ($0.states, $0.changes) })
    mailbox?.report(.showing)
    for _ in 0..<3 { mailbox?.reportChange() }
    mailbox = nil
    #expect(await Array(states) == [.showing])
    #expect(await Array(changes).count == 1)
  }
}

extension Array {
  /// `init(_:)` waits for everything that a stream delivers.
  ///
  /// - Parameter stream: `AsyncStream<Element>`. The stream. It must end.
  fileprivate init(_ stream: AsyncStream<Element>) async {
    self = []
    for await element in stream { append(element) }
  }
}
