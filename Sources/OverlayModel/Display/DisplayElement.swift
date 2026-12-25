// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

public import CoreGraphics

/// `DisplayElement` is one thing in a display list.
///
/// ## Purpose
///
/// Keeps the number of different things small. Every gauge is a combination of these, so the
/// drawing engine does not know any gauges, and new gauges need no new drawing code.
public enum DisplayElement: Sendable, Equatable {
  /// `shape(_:_:)` is a simple shape in one color.
  ///
  /// - Parameters:
  ///   - shape: `DisplayShape`. The shape and its place.
  ///   - color: `DisplayColor`. The color that fills it.
  case shape(_ shape: DisplayShape, _ color: DisplayColor)

  /// `outline(_:at:_:)` is any other shape in one color.
  ///
  /// - Parameters:
  ///   - outline: `Outline`. The shape. It is prepared once, so the same one should be used again
  ///     as long as it does not change.
  ///   - at: `SIMD2<Double>`. Where the zero point of the outline goes.
  ///   - color: `DisplayColor`. The color that fills it.
  case outline(_ outline: Outline, at: SIMD2<Double>, _ color: DisplayColor)

  /// `text(_:at:_:)` is a line of text in one color.
  ///
  /// - Parameters:
  ///   - line: `TextLine`. The text with its letters.
  ///   - at: `SIMD2<Double>`. Where the line begins, at the foot of the letters.
  ///   - color: `DisplayColor`. The color of the letters. Emoji keep their own colors, but are
  ///     as transparent as the letters.
  case text(_ line: TextLine, at: SIMD2<Double>, _ color: DisplayColor)

  /// `picture(_:center:size:)` is a picture with its own colors.
  ///
  /// - Parameters:
  ///   - image: `CGImage`. The picture. It is prepared once, so the same one should be used again
  ///     as long as it does not change.
  ///   - center: `SIMD2<Double>`. Where its middle goes.
  ///   - size: `SIMD2<Double>`. The width and height that it fills.
  case picture(_ image: CGImage, center: SIMD2<Double>, size: SIMD2<Double>)

  /// `group(_:)` is a number of elements that belong together.
  ///
  /// `DisplayGroup`. The elements, and what is done with all of them.
  indirect case group(DisplayGroup)

  /// `isVisible` tells if there is anything to draw.
  ///
  /// `Bool`. `false` if the element has no size, is fully transparent, or lacks a number.
  var isVisible: Bool {
    switch self {
    case .shape(let shape, let color):
      shape.isVisible && color.isVisible
    case .outline(let outline, let place, let color):
      !outline.curves.isEmpty && place.isFinite && color.isVisible
    case .text(let line, let place, let color):
      !(line.letters.isEmpty && line.pictures.isEmpty) && place.isFinite && color.isVisible
    case .picture(_, let center, let size):
      center.isFinite && size.isFinite && size.x > 0 && size.y > 0
    case .group(let group):
      group.isVisible
    }
  }
}
