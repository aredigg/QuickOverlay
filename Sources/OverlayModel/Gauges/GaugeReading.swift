// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

/// `GaugeReading` is what a gauge shows at one moment.
///
/// ## Purpose
///
/// Keeps the number apart from the place of the needle. A needle should move with every picture,
/// but a number that changes so quickly cannot be read.
public struct GaugeReading: Sendable, Hashable {
  /// `text` is the number.
  ///
  /// `String`. Ready to be shown, but without the unit. A dash if there is no value.
  public let text: String

  /// `position` is where the needle stands, or where the bar ends.
  ///
  /// `Double?`. From 0 at the lower end of the scale to 1 at the upper end. `nil` if there is no
  /// value.
  public let position: Double?

  /// `init(text:position:)` creates a reading.
  ///
  /// - Parameters:
  ///   - text: `String`. The number.
  ///   - position: `Double?`. From 0 to 1, or `nil` if there is no value.
  public init(text: String, position: Double?) {
    self.text = text
    self.position = position
  }
}
