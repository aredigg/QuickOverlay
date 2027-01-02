// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

public import Foundation

/// `ItemLayout` is where all items of a project are on a picture.
///
/// ## Purpose
///
/// Drawing an item, finding it below the mouse and the frame around it must agree about its place,
/// so all of them ask here.
public struct ItemLayout: Sendable {
  /// `frames` are the spaces that the items take.
  ///
  /// `[OverlayItem.ID: ItemFrame]`. One for each item that is not hidden.
  private let frames: [OverlayItem.ID: ItemFrame]

  /// `space` is the width and height of the picture.
  ///
  /// `SIMD2<Double>`. In units of 1/1080 of its shorter side.
  public let space: SIMD2<Double>

  /// `grid` is how the picture is divided.
  ///
  /// `PlacementGrid`. Also there if no item uses it.
  public let grid: PlacementGrid

  /// `init(_:in:cells:)` places the items on a picture.
  ///
  /// The picture can have another shape than the one that they were placed on. Nothing is cut off:
  /// items are moved as little as possible, and those that are too large get smaller.
  ///
  /// - Parameters:
  ///   - items: `[OverlayItem]`. The items.
  ///   - space: `SIMD2<Double>`. The width and height of the picture, in units of 1/1080 of its
  ///     shorter side.
  ///   - count: `Int`. How many cells the shorter side has.
  public init(
    _ items: [OverlayItem], in space: SIMD2<Double>, cells count: Int = PlacementGrid.standard
  ) {
    let grid = PlacementGrid(dividing: space, into: count)
    (self.space, self.grid) = (space, grid)
    let items = items.filter { !$0.isHidden }
    let single = items.filter { $0.mode != .position }.map { item in
      let place = ItemFrame(
        around: item.place.point(in: space), size: item.size(fitting: space))
      let frame = place.moved(by: place.offset(toFitInto: space))
      return (item.id, item.mode == .grid ? grid.cells(nearestTo: frame) : frame)
    }
    let zones = Dictionary(grouping: items.filter { $0.zone != nil }, by: \.zone)
    let stacked = zones.flatMap { zone, items in
      zone.map {
        ItemStack(items.sorted { $0.row < $1.row }, at: $0, in: space).columns.flatMap(\.self)
      } ?? []
    }
    frames = Dictionary(single + stacked.map { ($0.id, $0.frame) }) { first, _ in first }
  }

  /// `with(_:)` places other items on the same picture.
  ///
  /// - Parameter items: `[OverlayItem]`. The items.
  /// - Returns: `ItemLayout`. With the same grid.
  public func with(_ items: [OverlayItem]) -> ItemLayout {
    ItemLayout(items, in: space, cells: Int(grid.counts.min()))
  }

  /// `frame(of:)` tells where an item is.
  ///
  /// - Parameter item: `OverlayItem`. One of those that were placed.
  /// - Returns: `ItemFrame`. An empty space in the corner if the item is another one, or hidden.
  public func frame(of item: OverlayItem) -> ItemFrame {
    frames[item.id] ?? ItemFrame(around: .zero, size: .zero)
  }
}
