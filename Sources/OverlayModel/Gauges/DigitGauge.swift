// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

/// `DigitGauge` shows a value as a large number on a panel.
///
/// ## Purpose
///
/// A number is the most exact way to show a value, needs the least space, and suits everything
/// that can be measured. It has to be read in passing, so it is made as large as possible.
public struct DigitGauge: Gauge {
  /// `panel` is behind the texts.
  ///
  /// `DisplayElement`. Fills the whole space.
  private let panel: DisplayElement

  /// `texts` holds the name and the unit.
  ///
  /// `DisplayGroup`. They stay the same.
  private let texts: DisplayGroup

  /// `number` is where the value is written.
  ///
  /// `GaugeNumber`. Beside or above the unit.
  private let number: GaugeNumber

  /// `init(of:look:size:typesetter:)` creates a gauge with nothing but a number.
  ///
  /// The unit stands beside the number. In a space that is less than 1.6 times as wide as high, it
  /// goes below, because the number would otherwise be small. Only the shape of the space decides,
  /// so that gauges of the same size always match.
  ///
  /// - Parameters:
  ///   - subject: `GaugeSubject`. What it shows.
  ///   - look: `GaugeLook`. The colors.
  ///   - size: `SIMD2<Double>`. The width and height that it fills.
  ///   - typesetter: `Typesetter`. Arranges the texts.
  public init(
    of subject: GaugeSubject, look: GaugeLook = .standard, size: SIMD2<Double>,
    typesetter: Typesetter
  ) {
    let space = GaugeSpace(size)
    panel = space.panel(in: look)
    (texts, number) =
      space.size.x < 1.6 * space.size.y
      ? Self.below(of: subject, look: look, in: space, typesetter: typesetter)
      : Self.beside(of: subject, look: look, in: space, typesetter: typesetter)
  }

  /// `list(for:with:)` returns the panel with a number.
  ///
  /// - Parameters:
  ///   - reading: `GaugeReading`. The value. Its position is not used.
  ///   - typesetter: `Typesetter`. Arranges the number.
  /// - Returns: `DisplayList`. The whole gauge, from back to front.
  public func list(for reading: GaugeReading, with typesetter: Typesetter) -> DisplayList {
    DisplayList([panel, .group(texts), number.element(saying: reading.text, with: typesetter)])
  }

  /// `beside(of:look:in:typesetter:)` puts the unit beside the number, and the name above both.
  ///
  /// The number takes a little more than half of the height, or even more if there is no name. All
  /// other lengths follow from the height. If there is not enough width, everything is smaller and
  /// stays in the middle.
  ///
  /// - Parameters:
  ///   - subject: `GaugeSubject`. What the gauge shows.
  ///   - look: `GaugeLook`. The colors.
  ///   - space: `GaugeSpace`. The space to fill.
  ///   - typesetter: `Typesetter`. Arranges the texts.
  /// - Returns: `(texts: DisplayGroup, number: GaugeNumber)`. The name with the unit, and the
  ///   place for the number.
  private static func beside(
    of subject: GaugeSubject, look: GaugeLook, in space: GaugeSpace, typesetter: Typesetter
  ) -> (texts: DisplayGroup, number: GaugeNumber) {
    func row(height: Double) -> ValueRow {
      ValueRow(
        of: subject, look: look, size: (subject.isNamed ? 0.56 : 0.72) * height,
        typesetter: typesetter)
    }
    let height = space.height { row(height: $0).width + 0.34 * $0 }
    let row = row(height: height)
    let edge = space.size.x / 2 - 0.17 * height
    let foot = (subject.isNamed ? 0.33 : 0.25) * height
    let (unit, number) = row.parts(endingAt: [edge, foot], within: 2 * edge - row.unitWidth)
    let name = GaugeRow(naming: subject, look: look, size: 0.18 * height, typesetter: typesetter)
      .element(.start, at: [-edge, -0.203 * height], within: 2 * edge)
    return (DisplayGroup(DisplayList([name, unit])), number)
  }

  /// `below(of:look:in:typesetter:)` puts the unit below the number, and the name above it.
  ///
  /// All lengths follow from the size of the number, which is as large as possible. The space
  /// around the column is almost a third of it.
  ///
  /// - Parameters:
  ///   - subject: `GaugeSubject`. What the gauge shows.
  ///   - look: `GaugeLook`. The colors.
  ///   - space: `GaugeSpace`. The space to fill.
  ///   - typesetter: `Typesetter`. Arranges the texts.
  /// - Returns: `(texts: DisplayGroup, number: GaugeNumber)`. The name with the unit, and the
  ///   place for the number.
  private static func below(
    of subject: GaugeSubject, look: GaugeLook, in space: GaugeSpace, typesetter: Typesetter
  ) -> (texts: DisplayGroup, number: GaugeNumber) {
    let above = subject.isNamed ? 1.18 : 0.7
    let below = subject.symbol.isEmpty ? 0 : 0.41
    let share = 1 / (above + below + 0.6)
    let height = space.height { height in
      let style = look.style(size: share * height, weight: .bold)
      return subject.longestNumber(in: style, with: typesetter) + 0.6 * style.size
    }
    let size = share * height
    let room = space.size.x - 0.6 * size
    let column = ValueColumn(
      of: subject, look: look, size: size, foot: [0, (above - below) / 2 * size],
      rooms: (name: room, number: room, unit: room), typesetter: typesetter)
    return (column.texts, column.number)
  }
}
