// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

/// `SnappedMove` is how far items are moved when the user drags them.
///
/// ## Purpose
///
/// Nobody can hit the middle of a picture or the edge of another item exactly with a mouse. An item
/// that comes close is therefore pulled there, and lines show what it has been pulled to.
public struct SnappedMove: Hashable, Sendable {
  /// `Guide` is a line that an item was pulled to.
  ///
  /// ## Purpose
  ///
  /// The user sees why the item does not follow the mouse exactly.
  public struct Guide: Hashable, Sendable {
    /// `isVertical` tells the direction of the line.
    ///
    /// `Bool`. `true` if it goes from top to bottom.
    public let isVertical: Bool

    /// `position` is where the line is.
    ///
    /// `Double`. From the left edge if it goes from top to bottom, otherwise from the upper edge.
    public let position: Double
  }

  /// `offset` is how far the items are moved.
  ///
  /// `SIMD2<Double>`. To the right and down, in units of 1/1080 of the shorter side of the picture.
  public let offset: SIMD2<Double>

  /// `guides` are the lines that the items were pulled to.
  ///
  /// `[Guide]`. Empty if they just follow the mouse.
  public let guides: [Guide]

  /// `init(of:by:among:in:reach:)` finds out where items are pulled to.
  ///
  /// These are the middle and the thirds of the picture, its edges and the margin around it, and
  /// the edges and the middle of all other items. Items that fit on the picture never leave it.
  ///
  /// - Parameters:
  ///   - frame: `ItemFrame`. The space that the moved items took when the mouse was pressed.
  ///   - way: `SIMD2<Double>`. How far the mouse was moved since then.
  ///   - others: `[ItemFrame]`. The items that stay where they are.
  ///   - space: `SIMD2<Double>`. The width and height of the picture.
  ///   - reach: `Double`. How close an item must come before it is pulled. 0 if it shall follow the
  ///     mouse exactly.
  public init(
    of frame: ItemFrame, by way: SIMD2<Double>, among others: [ItemFrame], in space: SIMD2<Double>,
    reach: Double
  ) {
    let moved = frame.moved(by: way)
    let free = way + moved.offset(toFitInto: space)
    let start = frame.moved(by: free)
    guard reach > 0 else {
      (offset, guides) = (free, [])
      return
    }
    let (x, columns) = Self.pull(
      start.low.x, start.high.x, among: others.map { ($0.low.x, $0.high.x) }, in: space.x,
      reach: reach)
    let (y, rows) = Self.pull(
      start.low.y, start.high.y, among: others.map { ($0.low.y, $0.high.y) }, in: space.y,
      reach: reach)
    offset = free + [x, y]
    guides =
      columns.map { Guide(isVertical: true, position: $0) }
      + rows.map { Guide(isVertical: false, position: $0) }
  }

  /// `pull(_:_:among:in:reach:)` finds the nearest line in one direction.
  ///
  /// The edges of the picture are lines too, so nothing is ever pulled beyond them.
  ///
  /// - Parameters:
  ///   - low: `Double`. Where the moved items begin.
  ///   - high: `Double`. Where they end.
  ///   - others: `[(Double, Double)]`. Where each of the other items begins and ends.
  ///   - length: `Double`. The width or height of the picture.
  ///   - reach: `Double`. How close a line must be.
  /// - Returns: `(Double, [Double])`. How far the items are pulled, and all lines that they are at
  ///   then.
  private static func pull(
    _ low: Double, _ high: Double, among others: [(Double, Double)], in length: Double,
    reach: Double
  ) -> (Double, [Double]) {
    let (middle, margin) = ((low + high) / 2, OverlayItem.margin)
    var pairs = [(low, 0), (low, margin), (high, length - margin), (high, length)]
    pairs += [1.0 / 3, 1.0 / 2, 2.0 / 3].map { (middle, $0 * length) }
    for (start, end) in others {
      pairs += [(low, start), (low, end), (high, start), (high, end), (middle, (start + end) / 2)]
    }
    let ways = pairs.map { $0.1 - $0.0 }.filter { $0.magnitude <= reach }
    guard let way = ways.min(by: { $0.magnitude < $1.magnitude }) else { return (0, []) }
    let lines = pairs.filter { ($0.1 - $0.0 - way).magnitude < 0.001 }.map(\.1)
    return (way, Set(lines).sorted())
  }
}
