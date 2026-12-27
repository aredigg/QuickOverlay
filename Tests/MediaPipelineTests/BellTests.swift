// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import Synchronization
import Testing

@testable import MediaPipeline

/// `BellTests` guards that the drawing thread wakes up whenever there is something new.
@Suite(.timeLimit(.minutes(1))) struct BellTests {
  /// `Listener` is a thread that rests until the bell rings, again and again.
  ///
  /// ## Purpose
  ///
  /// Does what the drawing thread does, but without a screen.
  private final class Listener: Thread {
    /// `Notes` tells the test what the thread has heard.
    ///
    /// ## Purpose
    ///
    /// The thread writes it while the test reads it.
    final class Notes: Sendable {
      /// `heard` is how often the bell had rung when the thread last looked.
      ///
      /// `Atomic<Int>`. Grows from 0.
      let heard = Atomic<Int>(0)

      /// `turns` is how often the thread woke up.
      ///
      /// `Atomic<Int>`. Grows from 0.
      let turns = Atomic<Int>(0)
    }

    /// `notes` tells what the thread has heard.
    ///
    /// `Notes`. Shared with the test.
    let notes = Notes()

    /// `bell` is what the thread listens to.
    ///
    /// `Bell`. Other threads ring it.
    private let bell: Bell

    /// `count` is how often the bell will ring.
    ///
    /// `Int`. The thread ends then.
    private let count: Int

    /// `patience` is how long the thread rests at most.
    ///
    /// `Duration`. It rests again then, unless there is something new.
    private let patience: Duration

    /// `init(to:count:patience:)` prepares the thread.
    ///
    /// - Parameters:
    ///   - bell: `Bell`. What it listens to.
    ///   - count: `Int`. How often the bell will ring.
    ///   - patience: `Duration`. How long it rests at most.
    init(to bell: Bell, count: Int, patience: Duration) {
      self.bell = bell
      self.count = count
      self.patience = patience
    }

    /// `main()` rests until the bell has rung often enough.
    override func main() {
      var known = 0
      while known < count {
        guard bell.wait(after: known, atMost: patience) else { continue }
        known = bell.count
        notes.turns.add(1, ordering: .relaxed)
        notes.heard.store(known, ordering: .releasing)
      }
    }
  }

  /// `nobodySleepsThroughTheBell(patience:)` fails if the thread can go to rest just when something
  /// new comes, or if it wakes up without a reason.
  ///
  /// The time between two rings changes a little each time. So the bell also rings at the worst
  /// moments, which are when the thread is about to rest, and when a rest ends by itself.
  ///
  /// - Parameter patience: `Duration`. How long the thread rests at most.
  @Test(arguments: [Duration.seconds(60), .zero])
  func nobodySleepsThroughTheBell(patience: Duration) {
    let bell = Bell()
    let listener = Listener(to: bell, count: 5000, patience: patience)
    let notes = listener.notes
    listener.start()
    for number in 1...5000 {
      for _ in 0..<number % 400 { _ = notes.heard.load(ordering: .relaxed) }
      bell.ring()
      while notes.heard.load(ordering: .acquiring) < number, !Task.isCancelled {}
    }
    #expect(notes.turns.load(ordering: .relaxed) == 5000)
  }

  /// `aRestLastsUntilSomethingComes()` fails if the thread does not rest at all.
  ///
  /// The Mac would never save power.
  ///
  /// - Throws: `any Error`. If the test is stopped.
  @Test func aRestLastsUntilSomethingComes() async throws {
    let bell = Bell()
    for _ in 0..<3 { bell.ring() }
    let listener = Listener(to: bell, count: 4, patience: .seconds(60))
    listener.start()
    while listener.notes.heard.load(ordering: .acquiring) < 3 {
      try await Task.sleep(for: .milliseconds(1))
    }
    try await Task.sleep(for: .milliseconds(50))
    #expect(listener.notes.turns.load(ordering: .relaxed) == 1)
    #expect(!listener.isFinished)
    bell.ring()
    while !listener.isFinished { try await Task.sleep(for: .milliseconds(1)) }
  }

  /// `aRestCanHaveAnEnd()` fails if the thread takes the end of a rest for something new, or if it
  /// overlooks something new because the time is over already.
  @Test func aRestCanHaveAnEnd() {
    let bell = Bell()
    #expect(!bell.wait(after: 0, atMost: .milliseconds(1)))
    bell.ring()
    #expect(bell.wait(after: 0, atMost: .zero))
    #expect(!bell.wait(after: 1, atMost: .zero))
  }
}
