// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import OverlayFoundation

/// `FoundSensor` is a sensor that has measured something during a recording.
///
/// ## Purpose
///
/// Tells the user what a recording offers, without reading the values themselves.
public struct FoundSensor: Hashable, Sendable {
  /// `name` is what the camera calls the sensor.
  ///
  /// `String`. In English, such as "Accelerometer". A short code if it has no name.
  public let name: String

  /// `kinds` tells what was measured.
  ///
  /// `[MeasurementKind]`. Empty if the app does not know the sensor.
  public let kinds: [MeasurementKind]

  /// `rate` is how often it was measured.
  ///
  /// `Double`. Readings in a second.
  public let rate: Double

  /// `init(_:)` describes a stream of a GoPro.
  ///
  /// The result is `nil` if it has no readings.
  ///
  /// - Parameter stream: `GoProStream`. One sensor of one file.
  init?(_ stream: GoProStream) {
    guard let rate = stream.rate else { return nil }
    self.rate = rate
    name = stream.name ?? stream.key.description
    kinds = stream.kinds
  }
}
