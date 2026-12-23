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

  /// `reading(at:)` finds the last reading that was made at or before a moment, however old it is.
  ///
  /// This is the right value for everything that changes in steps, such as a gear or a setting.
  ///
  /// - Parameter moment: `SourceTime`. The moment to look for.
  /// - Returns: `Value?`. The reading. `nil` before the first one.
  @inlinable
  public func reading(at moment: SourceTime) -> Value? {
    times.index(at: moment).map { values[$0] }
  }
}

extension SampleSeries where Value: Interpolatable {
  /// `value(at:)` calculates the value at any moment.
  ///
  /// - Parameter moment: `SourceTime`. The moment to look for.
  /// - Returns: `Value?`. The exact reading if there is one, and otherwise a value between the last
  ///   and the next reading. `nil` before the first reading, after the last one, and if the two
  ///   are much further apart than usual.
  @inlinable
  public func value(at moment: SourceTime) -> Value? {
    guard let position = times.position(at: moment) else { return nil }
    let reading = values[position.index]
    guard position.fraction > 0 else { return reading }
    return reading.value(towards: values[position.index + 1], at: position.fraction)
  }
}
