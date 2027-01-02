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
  /// `[OverlayItem.ID: ItemFrame]`. One for each item.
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
    let frames = items.map { item in
      let frame = ItemFrame(around: item.place.point(in: space), size: item.size)
      return switch item.mode {
      case .free: (item.id, frame)
      case .grid: (item.id, grid.cells(nearestTo: frame))
      }
    }
    self.frames = Dictionary(frames) { first, _ in first }
  }

  /// `frame(of:)` tells where an item is.
  ///
  /// - Parameter item: `OverlayItem`. One of those that were placed.
  /// - Returns: `ItemFrame`. An empty space in the corner if the item is another one.
  public func frame(of item: OverlayItem) -> ItemFrame {
    frames[item.id] ?? ItemFrame(around: .zero, size: .zero)
  }
}
