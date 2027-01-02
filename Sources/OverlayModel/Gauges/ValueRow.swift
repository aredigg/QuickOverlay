// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

/// `ValueRow` is a number with its unit behind it.
///
/// ## Purpose
///
/// The unit stands still, and the number ends in front of it. When a number gets one digit more,
/// it grows to the left, and all other digits stay where they are.
struct ValueRow {
  /// `width` is how much space the row needs.
  ///
  /// `Double`. Enough for the longest number on the scale.
  var width: Double { longest + unitWidth }

  /// `longest` is the width of the longest number on the scale.
  ///
  /// `Double`. In units of the gauge.
  let longest: Double

  /// `unitWidth` is how much space the unit needs.
  ///
  /// `Double`. Together with the space in front of it. 0 if there is no unit.
  let unitWidth: Double

  /// `style` is how the number looks.
  ///
  /// `TextStyle`. Large and bold.
  private let style: TextStyle

  /// `unit` is the unit.
  ///
  /// `GaugeRow`. Less than half as large as the number.
  private let unit: GaugeRow

  /// `color` is the color of the number.
  ///
  /// `DisplayColor`. From the look.
  private let color: DisplayColor

  /// `init(of:look:size:typesetter:)` creates a row.
  ///
  /// - Parameters:
  ///   - subject: `GaugeSubject`. Has the unit and the scale.
  ///   - look: `GaugeLook`. The colors.
  ///   - size: `Double`. The size of the number.
  ///   - typesetter: `Typesetter`. Arranges the texts.
  init(of subject: GaugeSubject, look: GaugeLook, size: Double, typesetter: Typesetter) {
    style = look.style(size: size, weight: .bold)
    color = look.text
    longest = subject.longestNumber(in: style, with: typesetter)
    let symbol = typesetter.line(
      subject.symbol, style: look.style(size: 0.44 * size, weight: .medium))
    unit = GaugeRow(symbol, in: look.detail)
    unitWidth = unit.width > 0 ? unit.width + 0.13 * size : 0
  }

  /// `parts(endingAt:within:)` puts the row in its place.
  ///
  /// - Parameters:
  ///   - place: `SIMD2<Double>`. Where the row ends, at the foot of the letters.
  ///   - room: `Double`. How wide the number may become. Longer ones are drawn smaller.
  /// - Returns: `(unit: DisplayElement, number: GaugeNumber)`. The unit, which stays the same, and
  ///   the place for the number.
  func parts(
    endingAt place: SIMD2<Double>, within room: Double
  ) -> (unit: DisplayElement, number: GaugeNumber) {
    (
      unit.element(.end, at: place, within: unit.width),
      GaugeNumber(
        style: style, color: color, anchor: .end, place: place - [unitWidth, 0], room: room)
    )
  }
}
