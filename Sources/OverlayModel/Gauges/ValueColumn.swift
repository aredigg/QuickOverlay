// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

/// `ValueColumn` is a name, a number and a unit, one below the other.
///
/// ## Purpose
///
/// Round and narrow gauges have little width. A number can be larger there if nothing stands
/// beside it.
struct ValueColumn {
  /// `texts` holds the name and the unit.
  ///
  /// `DisplayGroup`. They stay the same.
  let texts: DisplayGroup

  /// `number` is where the value is written.
  ///
  /// `GaugeNumber`. Between the name and the unit.
  let number: GaugeNumber

  /// `init(of:look:size:foot:rooms:typesetter:)` creates a column.
  ///
  /// Name and unit are about a third as large as the number, and as close to it as they can be
  /// without touching it.
  ///
  /// - Parameters:
  ///   - subject: `GaugeSubject`. What is measured.
  ///   - look: `GaugeLook`. The colors.
  ///   - size: `Double`. The size of the number.
  ///   - foot: `SIMD2<Double>`. The middle of the number, at the foot of its digits.
  ///   - rooms: `(name: Double, number: Double, unit: Double)`. How wide each of them may be.
  ///     Longer ones are drawn smaller.
  ///   - typesetter: `Typesetter`. Arranges the texts.
  init(
    of subject: GaugeSubject, look: GaugeLook, size: Double, foot: SIMD2<Double>,
    rooms: (name: Double, number: Double, unit: Double), typesetter: Typesetter
  ) {
    number = GaugeNumber(
      style: look.style(size: size, weight: .bold), color: look.text, anchor: .middle, place: foot,
      room: rooms.number)
    let name = GaugeRow(naming: subject, look: look, size: 0.33 * size, typesetter: typesetter)
    let unit = typesetter.line(
      subject.symbol, style: look.style(size: 0.37 * size, weight: .medium))
    texts = DisplayGroup(
      DisplayList([
        name.element(.middle, at: foot - [0, 0.95 * size], within: rooms.name),
        GaugeRow(unit, in: look.detail)
          .element(.middle, at: foot + [0, 0.41 * size], within: rooms.unit),
      ]))
  }
}
