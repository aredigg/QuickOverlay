// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

extension [OverlayItem] {
  /// `stacking(_:at:in:)` puts some of the items at the set position that belongs to a point.
  ///
  /// The order of the items decides which one is in front. This stays as it is for all items at
  /// other places, because only those at the same position change places with each other.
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
    var items = map { ids.contains($0.id) ? $0.placed(at: zone) : $0 }
    let places = items.indices.filter { items[$0].zone == zone }
    var order = places.map { items[$0] }.filter { !ids.contains($0.id) }
    let index = ItemStack(order, at: zone, in: space).index(at: point)
    order.insert(contentsOf: items.filter { ids.contains($0.id) }, at: index)
    for (place, item) in zip(places, order) { items[place] = item }
    return items
  }
}
