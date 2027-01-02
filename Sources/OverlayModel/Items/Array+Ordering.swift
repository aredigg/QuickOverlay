// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

extension [OverlayItem] {
  /// `ordering(_:to:in:)` puts some of the items in front of others, or behind them.
  ///
  /// The items themselves keep their order. One step always changes what is seen: items that do not
  /// touch each other are skipped.
  ///
  /// - Parameters:
  ///   - ids: `Set<OverlayItem.ID>`. Stands for the items.
  ///   - order: `ItemOrder`. Where they go.
  ///   - layout: `ItemLayout`. Where the items are on the picture.
  /// - Returns: `[OverlayItem]`. All items, from back to front. The same as before if there is
  ///   nothing in the way.
  public func ordering(
    _ ids: Set<OverlayItem.ID>, to order: ItemOrder, in layout: ItemLayout
  ) -> [OverlayItem] {
    switch order {
    case .front: filter { !ids.contains($0.id) } + filter { ids.contains($0.id) }
    case .back: filter { ids.contains($0.id) } + filter { !ids.contains($0.id) }
    case .forward: bringingForward(ids, in: layout)
    case .backward: [OverlayItem](reversed()).bringingForward(ids, in: layout).reversed()
    }
  }

  /// `bringingForward(_:in:)` moves some of the items past the next one that they touch.
  ///
  /// - Parameters:
  ///   - ids: `Set<OverlayItem.ID>`. Stands for the items.
  ///   - layout: `ItemLayout`. Where the items are on the picture.
  /// - Returns: `[OverlayItem]`. All items.
  private func bringingForward(
    _ ids: Set<OverlayItem.ID>, in layout: ItemLayout
  ) -> [OverlayItem] {
    var items = self
    for item in reversed() where ids.contains(item.id) {
      let frame = layout.frame(of: item)
      guard let place = items.firstIndex(where: { $0.id == item.id }) else { continue }
      let next = items[place...].firstIndex {
        !ids.contains($0.id) && layout.frame(of: $0).overlap(with: frame) > 0
      }
      guard let next else { continue }
      items.remove(at: place)
      items.insert(item, at: next)
    }
    return items
  }
}
