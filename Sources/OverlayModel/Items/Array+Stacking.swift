// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

extension [OverlayItem] {
  /// `stacking(_:at:in:)` puts some of the items at the set position that belongs to a point.
  ///
  /// This does not change which item is in front of another one.
  ///
  /// - Parameters:
  ///   - ids: `Set<OverlayItem.ID>`. Stands for the items to move.
  ///   - point: `SIMD2<Double>`. Where the user lets them go, from the top left corner of the
  ///     picture.
  ///   - space: `SIMD2<Double>`. The width and height of the picture.
  /// - Returns: `[OverlayItem]`. All items. Those that were moved are between the ones that were
  ///   above and below the point.
  public func stacking(
    _ ids: Set<OverlayItem.ID>, at point: SIMD2<Double>, in space: SIMD2<Double>
  ) -> [OverlayItem] {
    let zone = PlacementZone(at: point, in: space)
    return stacking(ids, at: zone) { ItemStack($0, at: zone, in: space).index(at: point) }
  }

  /// `stacking(_:at:after:)` puts some of the items at a set position.
  ///
  /// - Parameters:
  ///   - ids: `Set<OverlayItem.ID>`. Stands for the items to move.
  ///   - zone: `PlacementZone`. The position.
  ///   - index: `([OverlayItem]) -> Int`. Gets the other items there that can be seen, from the
  ///     edge on. Tells how many of them come first.
  /// - Returns: `[OverlayItem]`. All items.
  func stacking(
    _ ids: Set<OverlayItem.ID>, at zone: PlacementZone, after index: ([OverlayItem]) -> Int
  ) -> [OverlayItem] {
    var items = map { ids.contains($0.id) ? $0.placed(at: zone) : $0 }
    let members = items.members(at: zone)
    var order = members.filter { !ids.contains($0.id) }
    let visible = order.filter { !$0.isHidden }
    let count = index(visible)
    let next = count < visible.count ? visible[count].id : nil
    let place = order.firstIndex { $0.id == next } ?? order.count
    order.insert(contentsOf: members.filter { ids.contains($0.id) }, at: place)
    guard order != members || Set(members.map(\.row)).count < members.count else { return items }
    for (row, member) in order.enumerated() {
      for index in items.indices where items[index].id == member.id { items[index].row = row }
    }
    return items
  }

  /// `members(at:)` are the items at a set position.
  ///
  /// - Parameter zone: `PlacementZone`. The position.
  /// - Returns: `[OverlayItem]`. From the edge on. Hidden ones too.
  func members(at zone: PlacementZone) -> [OverlayItem] {
    filter { $0.zone == zone }.sorted { $0.row < $1.row }
  }

  /// `duplicating(_:in:)` adds a copy of some of the items.
  ///
  /// - Parameters:
  ///   - ids: `Set<OverlayItem.ID>`. Stands for the items to copy.
  ///   - layout: `ItemLayout`. Where the items are now.
  /// - Returns: `(items: [OverlayItem], copies: Set<OverlayItem.ID>)`. All items, and what stands
  ///   for the new ones. They are in front of all others. In a stack, each comes right after the
  ///   one that it was made from.
  public func duplicating(
    _ ids: Set<OverlayItem.ID>, in layout: ItemLayout
  ) -> (items: [OverlayItem], copies: Set<OverlayItem.ID>) {
    var items = self
    var copies: Set<OverlayItem.ID> = []
    for id in map(\.id) where ids.contains(id) {
      guard let item = items.first(where: { $0.id == id }) else { continue }
      var copy = item.copy(in: layout)
      for index in items.indices where items[index].row > item.row { items[index].row += 1 }
      copy.row = item.row + 1
      items.append(copy)
      copies.insert(copy.id)
    }
    return (items, copies)
  }
}
