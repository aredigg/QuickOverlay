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
  private static let margin = 54.0

  /// `id` tells the item from all others in the project.
  ///
  /// `UUID`. Stays the same as long as the item exists.
  public let id: UUID

  /// `measure` is what it shows.
  ///
  /// `ItemMeasure`. Such as the speed.
  public let measure: ItemMeasure

  /// `style` is how it shows it.
  ///
  /// `GaugeStyle`. Such as a dial.
  public let style: GaugeStyle

  /// `width` is how wide it is.
  ///
  /// `Double`. In units of 1/1080 of the shorter side of the picture.
  private let width: Double

  /// `height` is how high it is.
  ///
  /// `Double`. In the same units.
  private let height: Double

  /// `place` is where it is.
  ///
  /// `ItemPlace`. On every video of the project.
  public let place: ItemPlace

  /// `size` is how wide and high it is.
  ///
  /// `SIMD2<Double>`. In units of 1/1080 of the shorter side of the picture.
  public var size: SIMD2<Double> { [width, height] }

  /// `template` is what stands for it in the library.
  ///
  /// `ItemTemplate`. The same measurement in the same style.
  var template: ItemTemplate { ItemTemplate(measure, as: style) }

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
    (measure, style) = (template.measure, template.style)
    let size = template.style.size
    (width, height) = (size.x, size.y)
    let least = pointwiseMin(size / 2 + margin, space / 2)
    place = ItemPlace(pointwiseMin(pointwiseMax(point, least), space - least), in: space)
  }

  /// `isPossible` tells if the numbers can be used.
  ///
  /// `Bool`. `false` if a file was damaged.
  var isPossible: Bool {
    place.isPossible && min(width, height) >= 1 && max(width, height) <= 100_000
  }
}
