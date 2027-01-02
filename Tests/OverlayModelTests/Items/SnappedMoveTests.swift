// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Testing

@testable import OverlayModel

/// `SnappedMoveTests` guards that items go where the user wants to have them.
@Suite struct SnappedMoveTests {
  /// `move(to:among:reach:)` drags an item of 200 × 100 on a picture of 1920 × 1080.
  ///
  /// - Parameters:
  ///   - target: `SIMD2<Double>`. Where the mouse puts its middle.
  ///   - others: `[ItemFrame]`. The other items.
  ///   - reach: `Double`. How close it must come before it is pulled.
  /// - Returns: `(middle: SIMD2<Double>, guides: [SnappedMove.Guide])`. Where its middle is then,
  ///   and the lines that are shown.
  private func move(
    to target: SIMD2<Double>, among others: [ItemFrame] = [], reach: Double = 10
  ) -> (middle: SIMD2<Double>, guides: [SnappedMove.Guide]) {
    let start = ItemFrame(around: [777, 333], size: [200, 100])
    let move = SnappedMove(
      of: start, by: target - start.middle, among: others, in: [1920, 1080], reach: reach)
    return (start.middle + move.offset, move.guides)
  }

  /// `itemsArePulledToLines(_:_:columns:rows:)` fails if an item is not pulled to the middle, a
  /// third, an edge or the margin of the picture, if it is pulled from too far away, or if the
  /// lines that are shown are others than those it was pulled to.
  ///
  /// - Parameters:
  ///   - target: `SIMD2<Double>`. Where the mouse puts the middle of the item.
  ///   - middle: `SIMD2<Double>`. Where it must be.
  ///   - columns: `[Double]`. The lines from top to bottom.
  ///   - rows: `[Double]`. The lines from left to right.
  @Test(
    arguments: [
      ([955, 700], [960, 700], [960], []), ([963, 548], [960, 540], [960], [540]),
      ([949, 700], [949, 700], [], []), ([645, 363], [640, 360], [640], [360]),
      ([1272, 723], [1280, 720], [1280], [720]), ([160, 110], [154, 104], [54], [54]),
      ([104, 45], [100, 50], [0], [0]), ([1760, 980], [1766, 976], [1866], [1026]),
      ([1815, 1034], [1820, 1030], [1920], [1080]),
    ] as [(SIMD2<Double>, SIMD2<Double>, [Double], [Double])])
  func itemsArePulledToLines(
    _ target: SIMD2<Double>, _ middle: SIMD2<Double>, columns: [Double], rows: [Double]
  ) {
    let moved = move(to: target)
    #expect(moved.middle == middle)
    #expect(moved.guides.filter(\.isVertical).map(\.position) == columns)
    #expect(moved.guides.filter { !$0.isVertical }.map(\.position) == rows)
  }

  /// `itemsArePulledToEachOther()` fails if an item cannot be lined up with another one or put
  /// right beside it, or if the nearer line does not win.
  @Test func itemsArePulledToEachOther() {
    let other = ItemFrame(around: [500, 800], size: [300, 140])
    #expect(move(to: [455, 600], among: [other]).middle == [450, 600])
    #expect(move(to: [555, 600], among: [other]).middle == [550, 600])
    #expect(move(to: [504, 600], among: [other]).middle == [500, 600])
    let beside = move(to: [754, 806], among: [other])
    #expect(beside.middle == [750, 800])
    #expect(beside.guides.map(\.position) == [650, 800])
    let near = ItemFrame(around: [958, 200], size: [200, 100])
    #expect(move(to: [957, 700], among: [near]).middle == [958, 700])
    let same = move(to: [957, 200], among: [near])
    #expect(same.guides.filter(\.isVertical).map(\.position) == [858, 958, 1058])
  }

  /// `theUserCanPlaceFreely()` fails if an item is pulled somewhere although the user does not want
  /// it.
  @Test func theUserCanPlaceFreely() {
    let moved = move(to: [959, 541], reach: 0)
    #expect(moved.middle == [959, 541] && moved.guides.isEmpty)
  }

  /// `itemsStayOnThePicture(_:)` fails if an item can be lost beside the picture, also if something
  /// pulls it there.
  ///
  /// - Parameter reach: `Double`. How close it must come before it is pulled.
  @Test(arguments: [0.0, 10, 300]) func itemsStayOnThePicture(_ reach: Double) {
    let other = ItemFrame(around: [1910, 20], size: [300, 140])
    for target in [[-900, 5000], [3000, -40], [1830, 30]] as [SIMD2<Double>] {
      let middle = move(to: target, among: [other], reach: reach).middle
      #expect(middle.x >= 100 && middle.x <= 1820 && middle.y >= 50 && middle.y <= 1030)
    }
    for width in [1930.0, 3000] {
      let wide = ItemFrame(around: [960, 540], size: [width, 100])
      let move = SnappedMove(of: wide, by: [400, 0], among: [], in: [1920, 1080], reach: reach)
      #expect(move.offset.x == 0)
    }
  }
}
