// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

extension [OverlayItem] {
  /// `stepping(_:_:units:in:)` moves some of the items by one step.
  ///
  /// How far this is depends on how each of them was placed. On the grid, it is one cell. In a
  /// stack, an item changes places with its neighbor, and goes to the next set position if it has
  /// none. Several items of a stack stay together. Items that were placed in the same way keep
  /// their distance to each other.
  ///
  /// - Parameters:
  ///   - ids: `Set<OverlayItem.ID>`. Stands for the items.
  ///   - direction: `StepDirection`. Where they go.
  ///   - units: `Double`. How far free items are moved.
  ///   - layout: `ItemLayout`. Where all items are now.
  /// - Returns: `[OverlayItem]`. All items. Nothing leaves the picture.
  public func stepping(
    _ ids: Set<OverlayItem.ID>, _ direction: StepDirection, units: Double, in layout: ItemLayout
  ) -> [OverlayItem] {
    var items = self
    for (mode, step) in [(PlacementMode.free, SIMD2(units, units)), (.grid, layout.grid.cell)] {
      let chosen = filter { ids.contains($0.id) && $0.mode == mode }
      guard let frame = ItemFrame(chosen.map(layout.frame)) else { continue }
      let move = SnappedMove(
        of: frame, by: direction.way * step, among: [], in: layout.space, reach: 0)
      for index in items.indices where ids.contains(items[index].id) && items[index].mode == mode {
        let frame = layout.frame(of: items[index]).moved(by: move.offset)
        items[index] = items[index].placed(at: frame, in: layout, as: mode)
      }
    }
    func turn(_ item: OverlayItem) -> Int {
      let rows = item.zone?.rows(direction) ?? 0
      return rows == 0 ? item.row : -rows * item.row
    }
    let stacked = filter { ids.contains($0.id) && $0.mode == .position }
      .sorted { turn($0) < turn($1) }
    return stacked.reduce(items) { $0.steppingInStack($1, direction) }
  }

  /// `steppingInStack(_:_:)` moves an item at a set position by one step.
  ///
  /// At the next position, it is at the side that it comes from.
  ///
  /// - Parameters:
  ///   - item: `OverlayItem`. The item.
  ///   - direction: `StepDirection`. Where it goes.
  /// - Returns: `[OverlayItem]`. All items.
  private func steppingInStack(_ item: OverlayItem, _ direction: StepDirection) -> [OverlayItem] {
    guard let zone = item.zone else { return self }
    let stack = members(at: zone).filter { !$0.isHidden }
    let rows = zone.rows(direction)
    if let row = stack.firstIndex(where: { $0.id == item.id }), rows != 0,
      stack.indices.contains(row + rows)
    {
      return stacking([item.id], at: zone) { _ in row + rows }
    }
    guard let next = zone.neighbor(direction) else { return self }
    let isFirst = direction == .down && next.vertical == .middle
    return stacking([item.id], at: next) { isFirst ? 0 : $0.count }
  }
}
