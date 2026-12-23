// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

/// `SampleSeries` holds all readings of one measurement, such as speed or heart rate.
///
/// ## Purpose
///
/// Everything that is shown, analyzed or exported comes from a series. It never changes, so it can
/// be used by several tasks at the same time without copying.
///
/// The type parameter `Value` is the type of the readings.
public struct SampleSeries<Value: Sendable>: Sendable {
  /// `times` holds the moment of each reading.
  ///
  /// `SampleTimes`. Often shared with other measurements from the same sensor.
  public let times: SampleTimes

  /// `values` holds what was measured.
  ///
  /// `[Value]`. One for each moment, in the same order.
  public let values: [Value]

  /// `init(times:values:)` joins times and values.
  ///
  /// The result is `nil` if there is not exactly one value for each moment.
  ///
  /// - Parameters:
  ///   - times: `SampleTimes`. The moment of each reading.
  ///   - values: `[Value]`. What was measured, in the same order.
  public init?(times: SampleTimes, values: [Value]) {
    guard times.moments.count == values.count else { return nil }
    self.times = times
    self.values = values
  }
}
