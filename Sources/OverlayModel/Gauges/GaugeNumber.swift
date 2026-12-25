// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

/// `GaugeNumber` is the place in a gauge where the value is written.
///
/// ## Purpose
///
/// The number is the only text that changes. A gauge decides once where it goes, and then only
/// needs to know what it says.
struct GaugeNumber: Sendable {
  /// `style` is how the number looks.
  ///
  /// `TextStyle`. Stays the same, because every size of a font has to be prepared.
  let style: TextStyle

  /// `color` is the color of the digits.
  ///
  /// `DisplayColor`. Usually the one that is easiest to read.
  let color: DisplayColor

  /// `anchor` is the part of the number that never moves.
  ///
  /// `GaugeRow.Anchor`. The end if a unit follows.
  let anchor: GaugeRow.Anchor

  /// `place` is where that part goes.
  ///
  /// `SIMD2<Double>`. At the foot of the digits.
  let place: SIMD2<Double>

  /// `room` is how wide the number may be.
  ///
  /// `Double`. Longer numbers are drawn smaller.
  let room: Double

  /// `element(saying:with:)` writes the number.
  ///
  /// - Parameters:
  ///   - text: `String`. The number at this moment.
  ///   - typesetter: `Typesetter`. Arranges the digits.
  /// - Returns: `DisplayElement`. The number in its place.
  func element(saying text: String, with typesetter: Typesetter) -> DisplayElement {
    GaugeRow(typesetter.line(text, style: style), in: color)
      .element(anchor, at: place, within: room)
  }
}
