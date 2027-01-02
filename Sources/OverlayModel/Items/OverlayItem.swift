// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

public import Foundation

/// `OverlayItem` is an item on the video.
///
/// ## Purpose
///
/// This is what a project stores of an item: what it shows, how, where and how large. What it draws
/// follows from this and from the recording, and is never stored.
public struct OverlayItem: Codable, Hashable, Identifiable, Sendable {
  /// `margin` is how far items stay away from the edges, if nobody has decided otherwise.
  ///
  /// `Double`. 5 % of the shorter side. Televisions can cut off a little.
  public static let margin = 54.0

  /// `id` tells the item from all others in the project.
  ///
  /// `UUID`. Stays the same as long as the item exists.
  public private(set) var id: UUID

  /// `measure` is what it shows.
  ///
  /// `ItemMeasure`. Such as the speed.
  public let measure: ItemMeasure

  /// `style` is how it shows it.
  ///
  /// `GaugeStyle`. Such as a dial.
  public private(set) var style: GaugeStyle

  /// `width` is how wide it is.
  ///
  /// `Double`. In units of 1/1080 of the shorter side of the picture.
  private var width: Double

  /// `height` is how high it is.
  ///
  /// `Double`. In the same units.
  private var height: Double

  /// `place` is where it is.
  ///
  /// `ItemPlace`. On every video of the project.
  public private(set) var place: ItemPlace

  /// `mode` is how it was placed.
  ///
  /// `PlacementMode`. Decides where it belongs on a picture of another shape.
  public private(set) var mode: PlacementMode

  /// `settings` is what the user has decided about its contents.
  ///
  /// `ItemSettings`. Everything else is up to the app.
  public var settings = ItemSettings()

  /// `row` is its place in the stack, if others are at the same set position.
  ///
  /// `Int`. The lowest one is at the edge. It says nothing about which item is in front.
  var row = 0

  /// `isLocked` tells if it is protected.
  ///
  /// `Bool`. If `true`, it cannot be moved or removed by mistake.
  public var isLocked = false

  /// `isHidden` tells if it is left out.
  ///
  /// `Bool`. If `true`, it is not on the video, and does not take any space either.
  public var isHidden = false

  /// `size` is how wide and high it is.
  ///
  /// `SIMD2<Double>`. In units of 1/1080 of the shorter side of the picture.
  public var size: SIMD2<Double> { [width, height] }

  /// `size(fitting:)` is how wide and high it can be on a small picture.
  ///
  /// - Parameter room: `SIMD2<Double>`. The width and height that there are.
  /// - Returns: `SIMD2<Double>`. `size` if there is enough room. Otherwise less, but in the same
  ///   proportion.
  func size(fitting room: SIMD2<Double>) -> SIMD2<Double> {
    size * min(1, (room / size).min())
  }

  /// `template` is what stands for it in the library.
  ///
  /// `ItemTemplate`. The same measurement in the same style.
  public var template: ItemTemplate { ItemTemplate(measure, as: style) }

  /// `speedDial` is the item that every new project begins with.
  ///
  /// `OverlayItem`. At the bottom left. Each project has it only once, so it always has the same
  /// identifier.
  static let speedDial = OverlayItem(
    ItemTemplate(.speed, as: .dial), at: [0, 1080], in: [1920, 1080],
    id: UUID(
      uuid: (
        0x8E, 0xCD, 0x3D, 0xB6, 0xC5, 0x7F, 0x49, 0x11, 0x96, 0xD6, 0x15, 0xCE, 0x99, 0xC6, 0x58,
        0x74
      )), margin: margin)

  /// `init(_:at:in:)` puts an item of the library on a picture.
  ///
  /// It is moved as little as possible, so that it is not cut off at the edges.
  ///
  /// - Parameters:
  ///   - template: `ItemTemplate`. What it shows, and how.
  ///   - point: `SIMD2<Double>`. Where its middle shall be, from the top left corner.
  ///   - space: `SIMD2<Double>`. The width and height of the picture.
  public init(_ template: ItemTemplate, at point: SIMD2<Double>, in space: SIMD2<Double>) {
    self.init(template, at: point, in: space, id: UUID(), margin: 0)
  }

  /// `corners` are the places that are tried for a new item, in this order.
  ///
  /// `[SIMD2<Double>]`. As parts of the width and height of the picture. The corners come first,
  /// because the most important part of a video is usually in the middle.
  private static let corners: [SIMD2<Double>] = [
    [0, 1], [1, 1], [0, 0], [1, 0], [0.5, 1], [0.5, 0], [0, 0.5], [1, 0.5], [0.5, 0.5],
  ]

  /// `init(_:beside:in:as:)` puts an item of the library where there is room for it.
  ///
  /// These are the corners, the middle of each edge and the middle of the picture. If something is
  /// everywhere, it is put where it hides the least. A set position that is empty comes before one
  /// that is taken.
  ///
  /// - Parameters:
  ///   - template: `ItemTemplate`. What it shows, and how.
  ///   - others: `[OverlayItem]`. What is on the picture already.
  ///   - layout: `ItemLayout`. Where the others are.
  ///   - mode: `PlacementMode`. How it is placed.
  public init(
    _ template: ItemTemplate, beside others: [OverlayItem], in layout: ItemLayout,
    as mode: PlacementMode
  ) {
    let (id, space) = (UUID(), layout.space)
    var item = OverlayItem(template, at: .zero, in: space, id: id, margin: 0)
    item.row = (others.map(\.row).max() ?? 0) + 1
    let choices = Self.corners.map { [item] corner in
      let frame = ItemFrame(around: corner * space, size: template.style.size)
      return item.placed(
        at: frame.moved(by: frame.offset(toFitInto: space, margin: Self.margin)), in: layout,
        as: mode)
    }
    let costs = choices.map { choice in
      let after = layout.with(others + [choice])
      let own = after.frame(of: choice)
      let hidden = others.map { own.overlap(with: after.frame(of: $0)) }.reduce(0, +)
      return (hidden, others.count { $0.zone != nil && $0.zone == choice.zone })
    }
    self = choices[costs.indices.min { costs[$0] < costs[$1] } ?? 0]
  }

  /// `placed(at:in:as:)` puts the item somewhere else.
  ///
  /// - Parameters:
  ///   - frame: `ItemFrame`. The space that it takes from now on.
  ///   - layout: `ItemLayout`. The picture that the user sees.
  ///   - mode: `PlacementMode`. How it is placed there. On a grid, it gets the nearest cells. A set
  ///     position is the one that belongs to the middle of the space.
  /// - Returns: `OverlayItem`. The same one at the new place. If it is only smaller because the
  ///   picture is, it remembers its real size.
  public func placed(
    at frame: ItemFrame, in layout: ItemLayout, as mode: PlacementMode
  ) -> OverlayItem {
    guard mode != .position else {
      return placed(at: PlacementZone(at: frame.middle, in: layout.space))
    }
    var item = self
    let frame = mode == .grid ? layout.grid.cells(nearestTo: frame) : frame
    item.mode = mode
    if mode == .grid || frame.size != size(fitting: layout.space) {
      (item.width, item.height) = (frame.size.x, frame.size.y)
    }
    item.place = ItemPlace(frame.middle, in: layout.space)
    return item
  }

  /// `zoom` is how large it is.
  ///
  /// `Double`. 1 if it is as large as in the library. If its proportions are others, it is the
  /// largest one of that kind that fits into its space.
  public var zoom: Double { (size / style.size).min() }

  /// `resized(to:in:)` makes the item larger or smaller, around its middle.
  ///
  /// - Parameters:
  ///   - size: `SIMD2<Double>`. The new width and height. On the grid, it gets whole cells.
  ///   - layout: `ItemLayout`. Where the item is now.
  /// - Returns: `OverlayItem`. The same one. ``ItemLayout`` keeps it on the picture.
  public func resized(to size: SIMD2<Double>, in layout: ItemLayout) -> OverlayItem {
    guard mode != .position else {
      var item = self
      (item.width, item.height) = (size.x, size.y)
      return item
    }
    let frame = ItemFrame(around: layout.frame(of: self).middle, size: size)
    return placed(at: frame, in: layout, as: mode)
  }

  /// `styled(as:in:)` shows the same value in another way.
  ///
  /// - Parameters:
  ///   - style: `GaugeStyle`. How it is shown.
  ///   - layout: `ItemLayout`. Where the item is now.
  /// - Returns: `OverlayItem`. At the same place, and as large in comparison to the library.
  public func styled(as style: GaugeStyle, in layout: ItemLayout) -> OverlayItem {
    var item = self
    item.style = style
    return item.resized(to: style.size * zoom, in: layout)
  }

  /// `copy(in:)` is another item that shows the same.
  ///
  /// It is a little closer to the middle of the picture, so that both can be seen. On the grid,
  /// this is one cell. At a set position, it is at the same one.
  ///
  /// - Parameter layout: `ItemLayout`. Where the item is now.
  /// - Returns: `OverlayItem`. It is not locked.
  func copy(in layout: ItemLayout) -> OverlayItem {
    var copy = self
    (copy.id, copy.isLocked) = (UUID(), false)
    guard mode != .position else { return copy }
    let (frame, step) = (layout.frame(of: self), mode == .grid ? layout.grid.cell : [24, 24])
    let way = step.replacing(with: -step, where: frame.middle .> layout.space / 2)
    return copy.placed(at: frame.moved(by: way), in: layout, as: mode)
  }

  /// `placed(at:)` puts the item at one of the nine set positions.
  ///
  /// - Parameter zone: `PlacementZone`. The position.
  /// - Returns: `OverlayItem`. The same one, and as large as before.
  func placed(at zone: PlacementZone) -> OverlayItem {
    var item = self
    (item.mode, item.place) = (.position, ItemPlace(zone))
    return item
  }

  /// `zone` is the set position of the item.
  ///
  /// `PlacementZone?`. `nil` if it was placed freely or on the grid.
  var zone: PlacementZone? {
    mode == .position
      ? PlacementZone(horizontal: place.horizontal, vertical: place.vertical) : nil
  }

  /// `init(_:at:in:id:margin:)` puts an item on a picture, and keeps it away from the edges.
  ///
  /// - Parameters:
  ///   - template: `ItemTemplate`. What it shows, and how.
  ///   - point: `SIMD2<Double>`. Where its middle shall be, from the top left corner.
  ///   - space: `SIMD2<Double>`. The width and height of the picture.
  ///   - id: `UUID`. Tells it from all others in the project.
  ///   - margin: `Double`. How far it stays away from the edges at least.
  private init(
    _ template: ItemTemplate, at point: SIMD2<Double>, in space: SIMD2<Double>, id: UUID,
    margin: Double
  ) {
    self.id = id
    mode = .free
    (measure, style) = (template.measure, template.style)
    let size = template.style.size
    (width, height) = (size.x, size.y)
    let frame = ItemFrame(around: point, size: size)
    place = ItemPlace(point + frame.offset(toFitInto: space, margin: margin), in: space)
  }

  /// `isPossible` tells if the numbers can be used.
  ///
  /// `Bool`. `false` if a file was damaged.
  var isPossible: Bool {
    place.isPossible && settings.isPossible && min(width, height) >= 1
      && max(width, height) <= 100_000
  }
}
