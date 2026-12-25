// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import OverlayModel
import Testing
import simd

/// `DisplayTransformTests` guards how groups are moved, turned and scaled.
@Suite struct DisplayTransformTests {
  /// `turnsGoClockwise()` fails if a needle goes the wrong way.
  @Test func turnsGoClockwise() {
    let quarter = DisplayTransform(turn: .pi / 2)
    #expect(simd_distance(quarter.place(of: [0, -10]), [10, 0]) < 1e-12)
    #expect(simd_distance(quarter.place(of: [10, 0]), [0, 10]) < 1e-12)
  }

  /// `scaleIsSeenBeforeTheMove()` fails if a larger group also ends up in another place.
  @Test func scaleIsSeenBeforeTheMove() {
    let transform = DisplayTransform(offset: [100, 50], turn: 1, scale: 3)
    #expect(transform.place(of: .zero) == [100, 50])
    #expect(abs(simd_distance(transform.place(of: [0, 7]), [100, 50]) - 21) < 1e-12)
    #expect(abs(transform.scale - 3) < 1e-12)
  }

  /// `groupsInsideGroupsAreCombined()` fails if a group inside another one is moved, turned or
  /// scaled in the wrong order.
  @Test func groupsInsideGroupsAreCombined() {
    let outer = DisplayTransform(offset: [30, -4], turn: 0.7, scale: 2)
    let inner = DisplayTransform(offset: [-5, 11], turn: -2.1, scale: 0.4)
    let combined = outer.placing(inner)
    for point in [SIMD2<Double>(0, 0), [1, 0], [0, 1], [-12, 34]] {
      let inSteps = outer.place(of: inner.place(of: point))
      #expect(simd_distance(combined.place(of: point), inSteps) < 1e-12)
    }
  }
}
