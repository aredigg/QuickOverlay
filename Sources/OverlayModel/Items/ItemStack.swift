// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

/// `ItemStack` is where the items at one of the nine set positions are.
///
/// ## Purpose
///
/// Several items at the same position must not hide each other. The user gets them lined up, with
/// the same distance everywhere, without having to measure anything.
struct ItemStack {
  /// `spacing` is the distance between two items.
  ///
  /// `Double`. In units of 1/1080 of the shorter side of the picture.
  static let spacing = 24.0

  /// `columns` are the items and the spaces that they take.
  ///
  /// `[[(id: OverlayItem.ID, frame: ItemFrame)]]`. The column at the edge comes first. Each of them
  /// begins at the edge as well.
  let columns: [[(id: OverlayItem.ID, frame: ItemFrame)]]

  /// `zone` is the position.
  ///
  /// `PlacementZone`. Decides where the stack begins, and in which direction it grows.
  private let zone: PlacementZone

  /// `init(_:at:in:)` stacks items.
  ///
  /// They begin at the upper or lower edge, so the first ones stay where they are when another one
  /// is added. In the middle, they are around it. If there is no room for another one, a new column
  /// begins beside the first one.
  ///
  /// - Parameters:
  ///   - items: `[OverlayItem]`. The items, from the edge to the middle. In the middle from top to
  ///     bottom.
  ///   - zone: `PlacementZone`. The position.
  ///   - space: `SIMD2<Double>`. The width and height of the picture.
  init(_ items: [OverlayItem], at zone: PlacementZone, in space: SIMD2<Double>) {
    self.zone = zone
    let room = space - 2 * OverlayItem.margin
    let items = items.map { (id: $0.id, size: $0.size(fitting: room)) }
    var groups: [[(id: OverlayItem.ID, size: SIMD2<Double>)]] = []
    var used = 0.0
    for item in items {
      if groups.isEmpty || used + item.size.y > room.y {
        groups.append([])
        used = 0
      }
      groups[groups.count - 1].append(item)
      used += item.size.y + Self.spacing
    }
    let widths = groups.map { $0.map(\.size.x).max() ?? 0 }
    let lefts = Self.starts(of: widths, from: zone.horizontal, in: space.x)
    columns = zip(groups, zip(lefts, widths)).map { group, column in
      let tops = Self.starts(of: group.map(\.size.y), from: zone.vertical, in: space.y)
      return zip(group, tops).map { item, top in
        let (left, width) = column
        let own = Self.starts(of: [item.size.x], from: zone.horizontal, in: width, margin: 0)[0]
        let corner = SIMD2(left + own, top)
        let frame = ItemFrame(around: corner + item.size / 2, size: item.size)
        return (item.id, frame.moved(by: frame.offset(toFitInto: space)))
      }
    }
  }

  /// `starts(of:from:in:margin:)` puts several lengths one after the other.
  ///
  /// - Parameters:
  ///   - lengths: `[Double]`. The widths or the heights.
  ///   - anchor: `ItemPlace.Anchor`. The edge at which the first one is. In the middle, they are
  ///     around it.
  ///   - whole: `Double`. The width or height of the picture.
  ///   - margin: `Double`. How far the first one is away from the edge.
  /// - Returns: `[Double]`. Where each of them begins, from the left or upper edge.
  private static func starts(
    of lengths: [Double], from anchor: ItemPlace.Anchor, in whole: Double,
    margin: Double = OverlayItem.margin
  ) -> [Double] {
    var starts: [Double] = []
    var next = margin
    for length in lengths {
      starts.append(next)
      next += length + spacing
    }
    switch anchor {
    case .start: return starts
    case .middle:
      let shift = (whole - (next - spacing - margin)) / 2 - margin
      return starts.map { $0 + shift }
    case .end: return zip(starts, lengths).map { whole - $0 - $1 }
    }
  }

  /// `index(at:)` tells between which items a new one comes.
  ///
  /// - Parameter point: `SIMD2<Double>`. Where the user lets it go.
  /// - Returns: `Int`. How many items of the stack come before it.
  func index(at point: SIMD2<Double>) -> Int {
    func distance(_ column: [(id: OverlayItem.ID, frame: ItemFrame)]) -> Double {
      guard let frame = ItemFrame(column.map(\.frame)) else { return .infinity }
      return max(frame.low.x - point.x, point.x - frame.high.x, 0)
    }
    guard let nearest = columns.indices.min(by: { distance(columns[$0]) < distance(columns[$1]) })
    else { return 0 }
    let before = columns[nearest].filter { _, frame in
      zone.vertical == .end ? frame.middle.y > point.y : frame.middle.y < point.y
    }
    return columns[..<nearest].map(\.count).reduce(0, +) + before.count
  }
}
