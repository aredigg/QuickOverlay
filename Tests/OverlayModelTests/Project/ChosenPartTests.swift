// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import OverlayFoundation
import Testing

@testable import OverlayModel

/// `ChosenPartTests` guards that the user gets exactly the part that was marked.
@Suite struct ChosenPartTests {
  /// `time(_:)` is a moment.
  ///
  /// - Parameter seconds: `Int64?`. In seconds.
  /// - Returns: `VideoTime?`. `nil` if there is none.
  private func time(_ seconds: Int64?) -> VideoTime? {
    seconds.map { VideoTime(nanoseconds: $0 * 1_000_000_000) }
  }

  /// `theLastMarkWins(_:first:last:)` fails if a part could end before it begins, or if a new mark
  /// is refused because of an old one.
  ///
  /// - Parameters:
  ///   - marks: `[Int64]`. Seconds. Positive ones mark the start, and negative ones the end.
  ///   - first: `Int64?`. Where the part must begin.
  ///   - last: `Int64?`. Where it must end.
  @Test(
    arguments: [
      ([3, -8], 3, 8), ([-8, 3], 3, 8), ([3, -8, 9], 9, nil), ([3, -8, -2], nil, 2),
      ([5, -5], 5, 5), ([3, 4], 4, nil),
    ] as [([Int64], Int64?, Int64?)])
  func theLastMarkWins(_ marks: [Int64], first: Int64?, last: Int64?) {
    var part = ChosenPart()
    #expect(part.isWhole)
    for mark in marks {
      if mark > 0 { part.begin(at: time(mark)) } else { part.end(at: time(-mark)) }
    }
    #expect(part.first == time(first) && part.last == time(last))
    #expect(!part.isWhole && part.isPossible)
  }
}
