// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

/// `Gauge` shows one value in a certain style.
///
/// ## Purpose
///
/// Every measurement can be shown in every style, so a measurement knows nothing about styles, and
/// a style knows nothing about measurements. A new style is a new type, and nothing else changes.
///
/// A gauge prepares everything that stays the same when it is created. For each picture it only
/// adds what moves. It does not remember what it has shown before, so every picture can be drawn
/// at any time.
public protocol Gauge: Sendable {
  /// `init(of:look:size:typesetter:)` creates a gauge.
  ///
  /// - Parameters:
  ///   - subject: `GaugeSubject`. What it shows.
  ///   - look: `GaugeLook`. The colors.
  ///   - size: `SIMD2<Double>`. The width and height that it may use. Its zero point is in the
  ///     middle. It never draws outside of this space, and it draws nothing if there is none.
  ///   - typesetter: `Typesetter`. Arranges the texts.
  init(of subject: GaugeSubject, look: GaugeLook, size: SIMD2<Double>, typesetter: Typesetter)

  /// `list(for:with:)` returns what the gauge shows at one moment.
  ///
  /// - Parameters:
  ///   - reading: `GaugeReading`. The value at that moment.
  ///   - typesetter: `Typesetter`. Arranges the number. It does not have to be the same as before,
  ///     because every thread has one of its own.
  /// - Returns: `DisplayList`. The whole gauge, from back to front.
  func list(for reading: GaugeReading, with typesetter: Typesetter) -> DisplayList
}
