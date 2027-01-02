// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

/// `GaugeRow` is something that stands on a line: a text, or an icon with a name.
///
/// ## Purpose
///
/// Names, units and numbers can have any length. They depend on the user, the region and the
/// recording. A row knows how much space it needs, and becomes smaller if there is less. Nothing is
/// ever cut off, because half of a number says something else.
struct GaugeRow {
  /// `Anchor` is the part of a row that is put on a certain place.
  ///
  /// ## Purpose
  ///
  /// A name begins at an edge, the number of a dial is in the middle, and a number in front of its
  /// unit must end there.
  enum Anchor: Sendable {
    /// `start` puts the left end on the place.
    case start

    /// `middle` puts the middle on the place.
    case middle

    /// `end` puts the right end on the place.
    case end

    /// `share` is how much of the row is to the left of the place.
    ///
    /// `Double`. From 0 to 1.
    fileprivate var share: Double {
      switch self {
      case .start: 0
      case .middle: 0.5
      case .end: 1
      }
    }
  }

  /// `width` is how much space the row needs.
  ///
  /// `Double`. In the same units as the sizes of texts.
  let width: Double

  /// `content` holds what is drawn.
  ///
  /// `DisplayList`. Begins at the zero point, and stands on it.
  private let content: DisplayList

  /// `init(_:in:)` creates a row with a text.
  ///
  /// - Parameters:
  ///   - line: `TextLine`. The text.
  ///   - color: `DisplayColor`. The color of its letters.
  init(_ line: TextLine, in color: DisplayColor) {
    width = line.width
    content = DisplayList([.text(line, at: .zero, color)])
  }

  /// `init(naming:look:size:typesetter:)` creates a row with the icon and the name of what is
  /// measured.
  ///
  /// - Parameters:
  ///   - subject: `GaugeSubject`. What is measured. It does not need to have an icon or a name.
  ///   - look: `GaugeLook`. The colors.
  ///   - size: `Double`. The size of the text. The icon is as high.
  ///   - typesetter: `Typesetter`. Arranges the name.
  init(naming subject: GaugeSubject, look: GaugeLook, size: Double, typesetter: Typesetter) {
    let line = typesetter.line(subject.label, style: look.style(size: size, weight: .medium))
    var content = DisplayList()
    var start = 0.0
    if let icon = subject.icon {
      let scale = size / 100
      let place = SIMD2(-scale * icon.topLeft.x, -line.capitalHeight / 2)
      content.add(
        .group(
          DisplayGroup(
            DisplayList([.outline(icon, at: .zero, look.accent)]),
            transform: DisplayTransform(offset: place, scale: scale))))
      start = scale * (icon.bottomRight.x - icon.topLeft.x)
      if !line.text.isEmpty { start += 0.3 * size }
    }
    content.add(.text(line, at: [start, 0], look.detail))
    width = start + line.width
    self.content = content
  }

  /// `element(_:at:within:)` puts the row in its place.
  ///
  /// - Parameters:
  ///   - anchor: `Anchor`. Which part of the row is put there.
  ///   - place: `SIMD2<Double>`. Where that part goes, at the foot of the letters.
  ///   - room: `Double`. The largest width that the row may have. It is drawn smaller if it needs
  ///     more.
  /// - Returns: `DisplayElement`. Cannot be seen if there is no room.
  func element(
    _ anchor: Anchor, at place: SIMD2<Double>, within room: Double
  ) -> DisplayElement {
    let scale = width > room ? max(room, 0) / width : 1
    let start = place - SIMD2(anchor.share * scale * width, 0)
    return .group(
      DisplayGroup(content, transform: DisplayTransform(offset: start, scale: scale)))
  }
}
