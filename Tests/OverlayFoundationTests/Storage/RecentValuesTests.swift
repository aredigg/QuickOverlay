// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import OverlayFoundation
import Testing

/// `RecentValuesTests` guards the memory for texts and letters, which every frame reads.
@Suite struct RecentValuesTests {
  /// `Made` is a value that tells how many like it are still in memory.
  ///
  /// ## Purpose
  ///
  /// Shows from the outside what the storage holds on to.
  private final class Made {
    /// `Count` holds how many values exist.
    ///
    /// ## Purpose
    ///
    /// Is shared by all values of one test.
    final class Count {
      /// `alive` is how many values are in memory.
      ///
      /// `Int`. Zero or more.
      var alive = 0
    }

    /// `count` is where this value reports itself.
    ///
    /// `Count`. Shared by all values of one test.
    private let count: Count

    /// `init(count:)` creates a value and reports it.
    ///
    /// - Parameter count: `Count`. Where to report.
    init(count: Count) {
      self.count = count
      count.alive += 1
    }

    /// `deinit` reports that the value is gone.
    deinit {
      count.alive -= 1
    }
  }

  /// `usedValuesStay()` fails if a value that is used all the time is made more than once, also
  /// while many others come and go.
  @Test func usedValuesStay() {
    var values = RecentValues<Int, Int>(limit: 10)
    var timesMade = 0
    for other in 1...1_000 {
      _ = values.value(for: other) { other }
      let kept = values.value(for: 0) {
        timesMade += 1
        return 42
      }
      #expect(kept == 42)
    }
    #expect(timesMade == 1)
  }

  /// `unusedValuesGo()` fails if the memory grows with every new value.
  @Test func unusedValuesGo() {
    var values = RecentValues<Int, Made>(limit: 10)
    let count = Made.Count()
    for key in 0..<1_000 {
      _ = values.value(for: key) { Made(count: count) }
      #expect(count.alive <= 20)
    }
    #expect(count.alive >= 10)
  }

  /// `largeValuesCountMore()` fails if a few large values can fill the memory, or if one that is
  /// larger than the limit is made again each time.
  @Test func largeValuesCountMore() {
    var values = RecentValues<Int, Made>(limit: 100) { _ in 30 }
    let count = Made.Count()
    for key in 0..<100 { _ = values.value(for: key) { Made(count: count) } }
    #expect((3...6).contains(count.alive))
    var huge = RecentValues<Int, Made>(limit: 100) { _ in 1_000 }
    let first = huge.value(for: 1) { Made(count: count) }
    #expect(huge.value(for: 1) { Made(count: count) } === first)
  }
}
